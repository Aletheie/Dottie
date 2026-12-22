import Testing
@testable import Dottie

struct OwnerScopeTests {
    private let acme = RepositoryOwner(login: "acme")
    private let hooli = RepositoryOwner(login: "Hooli")
    private let me = RepositoryOwner(login: "anna-test", isPersonal: true)

    @Test func choicesKeepASelectedOwnerAndListThePersonalAccountLast() {
        #expect(OwnerScope(owners: [acme]).choices(from: [me, hooli]) == [acme, hooli, me])
    }

    @Test func anOwnerIsListedOnceAsItIsOffered() {
        let offered = RepositoryOwner(login: "Acme", name: "Acme Inc.")
        #expect(OwnerScope(owners: [acme]).choices(from: [offered]) == [offered])
    }

    @Test func selectingIgnoresTheCaseOfTheLogin() {
        let scope = OwnerScope(owners: [acme]).settingSelected(true, for: RepositoryOwner(login: "ACME"))
        #expect(scope.owners.map(\.login) == ["ACME"])
        #expect(scope.contains(acme))
        #expect(scope.settingSelected(false, for: acme) == .all)
    }

    @Test func aScopeCoversItsOwnersAndAnEmptyOneCoversEveryone() {
        #expect(OwnerScope.all.covers(ownerLogin: "hooli"))
        #expect(OwnerScope(owners: [acme]).covers(ownerLogin: "ACME"))
        #expect(!OwnerScope(owners: [acme]).covers(ownerLogin: "hooli"))
    }
}
