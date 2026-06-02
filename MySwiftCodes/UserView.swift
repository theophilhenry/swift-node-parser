import Foundation

protocol UserViewInput: AnyObject {
    func showUser(user: User)
}

protocol UserViewOutput: AnyObject {
    func didTapFetchButton()
}

class UserView: NSObject, UserViewInput {
    var presenter: UserViewOutput?
    
    func tapFetchButton() {
        presenter?.didTapFetchButton()
    }
    
    func showUser(user: User) {
        print("View displaying: \(user.name), \(user.age), \(user.gender.description)")
    }
}

struct User {
  let name: String
  let age: Int
  let gender: Gender
}

enum Gender {
    case male
    case female

    var description: String {
        switch self {
        case .male:
            return "Male"
        case .female:
            return "Female"
        }
    }
}