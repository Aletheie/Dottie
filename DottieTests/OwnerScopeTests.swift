import Testing
@testable import Dottie

struct OwnerScopeTests {
    private let acme = RepositoryOwner(login: "acme")
    private let hooli = RepositoryOwner(login: "Hooli")
    private let sam = RepositoryOwner(login: "sam", isPersonal: true)

    @Test func choicesListOrganizationsByNameAndThePersonalAccountLast() {
        #expect(OwnerScope.all.choices(from: [sam, hooli, acme]) == [acme, hooli, sam])
    }

    @Test func aSelectedOwnerThatIsNoLongerOfferedStaysAmongTheChoices() {
        let scope = OwnerScope(owners: [hooli])
        #expect(scope.choices(from: [acme, sam]) == [acme, hooli, sam])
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
