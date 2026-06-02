import Foundation
import SwiftSyntax
import SwiftParser

// MARK: - 1. JSON Schema
struct GraphData: Codable {
    var nodes: [Node]
    var links: [Link]
}

struct Node: Codable {
    let id: String
    let type: String
    let filePath: String
}

struct Link: Codable {
    let source: String
    let target: String
    let type: String
}

// MARK: - 2. The Complete AST Visitor
class ArchitectureVisitor: SyntaxVisitor {
    var nodes: [Node] = []
    var links: [Link] = []
    
    let currentFilePath: String
    private var currentScopeName: String? // Tracks the active structure we are traversing inside
    
    // Filter out common native primitives to protect your visualization from clutter
    private let systemTypes = ["String", "Int", "Bool", "Double", "Float", "NSObject", "AnyObject", "CGFloat", "Void"]
    
    init(filePath: String) {
        self.currentFilePath = filePath
        super.init(viewMode: .sourceAccurate) 
    }
    
    // MARK: - Parse Classes
    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        let className = node.name.text
        nodes.append(Node(id: className, type: "class", filePath: currentFilePath))
        currentScopeName = className
        
        // Extract Base Class or Protocol Conformance
        if let inheritanceClause = node.inheritanceClause {
            for element in inheritanceClause.inheritedTypes {
                if let identifierType = element.type.as(IdentifierTypeSyntax.self) {
                    let targetType = identifierType.name.text
                    if !systemTypes.contains(targetType) {
                        links.append(Link(source: className, target: targetType, type: "conforms_to"))
                    }
                }
            }
        }
        return .visitChildren
    }
    
    override func visitPost(_ node: ClassDeclSyntax) {
        currentScopeName = nil
    }
    
    // MARK: - Parse Protocols
    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        let protocolName = node.name.text
        nodes.append(Node(id: protocolName, type: "protocol", filePath: currentFilePath))
        currentScopeName = protocolName
        
        return .visitChildren
    }
    
    override func visitPost(_ node: ProtocolDeclSyntax) {
        currentScopeName = nil
    }

    // MARK: - Parse Structs
    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        let structName = node.name.text
        nodes.append(Node(id: structName, type: "struct", filePath: currentFilePath))
        currentScopeName = structName
        
        // Struct conformance mapping
        if let inheritanceClause = node.inheritanceClause {
            for element in inheritanceClause.inheritedTypes {
                if let identifierType = element.type.as(IdentifierTypeSyntax.self) {
                    let targetType = identifierType.name.text
                    if !systemTypes.contains(targetType) {
                        links.append(Link(source: structName, target: targetType, type: "conforms_to"))
                    }
                }
            }
        }
        return .visitChildren
    }
    
    override func visitPost(_ node: StructDeclSyntax) {
        currentScopeName = nil
    }

    // MARK: - Parse Enums
    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        let enumName = node.name.text
        nodes.append(Node(id: enumName, type: "enum", filePath: currentFilePath))
        currentScopeName = enumName
        
        // Enum raw value or protocol conformance mapping
        if let inheritanceClause = node.inheritanceClause {
            for element in inheritanceClause.inheritedTypes {
                if let identifierType = element.type.as(IdentifierTypeSyntax.self) {
                    let targetType = identifierType.name.text
                    if !systemTypes.contains(targetType) {
                        links.append(Link(source: enumName, target: targetType, type: "conforms_to"))
                    }
                }
            }
        }
        return .visitChildren
    }
    
    override func visitPost(_ node: EnumDeclSyntax) {
        currentScopeName = nil
    }

    // MARK: - Parse Extensions (Catches isolated type conformances)
    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        guard let identifierType = node.extendedType.as(IdentifierTypeSyntax.self) else {
            return .visitChildren
        }
        let extendedTypeName = identifierType.name.text
        
        if systemTypes.contains(extendedTypeName) {
            return .visitChildren
        }
        
        // Map conformances added via an extension block
        if let inheritanceClause = node.inheritanceClause {
            for element in inheritanceClause.inheritedTypes {
                if let inheritedIdentifier = element.type.as(IdentifierTypeSyntax.self) {
                    let protocolName = inheritedIdentifier.name.text
                    
                    if !systemTypes.contains(protocolName) {
                        links.append(Link(source: extendedTypeName, target: protocolName, type: "conforms_to"))
                    }
                }
            }
        }
        
        return .visitChildren
    }
    
    // MARK: - Parse Stored Properties (has_property)
    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        guard let scope = currentScopeName else { return .visitChildren }
        
        for binding in node.bindings {
            if let typeAnnotation = binding.typeAnnotation {
                var typeSyntax = typeAnnotation.type
                
                if let optionalType = typeSyntax.as(OptionalTypeSyntax.self) {
                    typeSyntax = optionalType.wrappedType
                }
                
                if let identifierType = typeSyntax.as(IdentifierTypeSyntax.self) {
                    let typeName = identifierType.name.text
                    if !systemTypes.contains(typeName) {
                        links.append(Link(source: scope, target: typeName, type: "has_property"))
                    }
                }
            }
        }
        return .visitChildren
    }
    
    // MARK: - Parse Initializations (initialize)
    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        guard let scope = currentScopeName else { return .visitChildren }
        
        if let identifierExpr = node.calledExpression.as(DeclReferenceExprSyntax.self) {
            let calledName = identifierExpr.baseName.text
            
            if let firstChar = calledName.first, firstChar.isUppercase {
                if !systemTypes.contains(calledName) && calledName != scope {
                    links.append(Link(source: scope, target: calledName, type: "initialize"))
                }
            }
        }
        return .visitChildren
    }
}

// MARK: - 3. Engine Execution
func generateGraph(sourceDirectory: String, outputFilePath: String) {
    let fileManager = FileManager.default
    guard let enumerator = fileManager.enumerator(atPath: sourceDirectory) else {
        print("❌ Could not read directory: \(sourceDirectory)")
        return
    }
    
    var allNodes: [Node] = []
    var allLinks: [Link] = []
    
    print("🔍 Scanning codebase structures and dependencies...")
    for case let file as String in enumerator {
        guard file.hasSuffix(".swift") else { continue }
        
        let fullPath = (sourceDirectory as NSString).appendingPathComponent(file)
        guard let sourceCode = try? String(contentsOfFile: fullPath, encoding: .utf8) else { continue }
        
        let sourceFileSyntax = Parser.parse(source: sourceCode)
        
        let visitor = ArchitectureVisitor(filePath: fullPath)
        visitor.walk(sourceFileSyntax)
        
        allNodes.append(contentsOf: visitor.nodes)
        allLinks.append(contentsOf: visitor.links)
    }
    
    let graphData = GraphData(nodes: allNodes, links: allLinks)
    let encoder = JSONEncoder()
    encoder.outputFormatting = .prettyPrinted
    
    do {
        let jsonData = try encoder.encode(graphData)
        try jsonData.write(to: URL(fileURLWithPath: outputFilePath))
        print("✅ Success! Extracted \(allNodes.count) nodes and \(allLinks.count) structural links.")
        print("📂 Saved to: \(outputFilePath)")
    } catch {
        print("❌ Failed to save JSON: \(error)")
    }
}

// MARK: - CLI Argument Entry Point
let arguments = CommandLine.arguments

guard arguments.count > 1 else {
    print("❌ Error: Missing target directory path.\n\nUsage: graph-generator <target-source-directory> [output-json-destination]")
    exit(1)
}

let targetProjectFolder = arguments[1]
let outputLocation = arguments.count > 2 ? arguments[2] : "./graphData.json"

generateGraph(sourceDirectory: targetProjectFolder, outputFilePath: outputLocation)