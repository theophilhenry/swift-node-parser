import Foundation

class UserPresenter: NSObject, UserViewOutput {
    // Note: In a real app, this should be 'weak' to avoid circular deps
    var view: UserViewInput?
}

extension UserPresenter: UserViewOutput {
    func didTapFetchButton() {
        let user = User(name: "John Doe", age: 30, gender: .male)
        view?.showUser(user: user)
    }
}