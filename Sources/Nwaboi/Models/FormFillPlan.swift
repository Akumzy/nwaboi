import ApplicationServices
import CoreGraphics
import Foundation
import NwaboiCore

struct FormFillPlan: Identifiable {
    let id = UUID()
    let appName: String
    let items: [FormFillItem]
}

struct FormFillItem: Identifiable {
    let id = UUID()
    let label: String
    let value: String
    let role: String
    let frame: CGRect?
}

struct FormFillDraft {
    let plan: FormFillPlan
    let targets: [FormFillTarget]
}

struct FormFillTarget {
    let item: FormFillItem
    let element: AXUIElement
}

struct FormFillResult {
    let appliedCount: Int
    let skippedCount: Int
}

struct UserProfile {
    let fields: [ProfileField]

    static let empty = UserProfile(fields: [])

    init(fields: [ProfileField]) {
        self.fields = fields
    }

    init(settings: UserProfileSettings) {
        fields = [
            ProfileField(keys: ["first name", "firstname", "given name"], value: settings.firstName),
            ProfileField(keys: ["last name", "lastname", "surname", "family name"], value: settings.lastName),
            ProfileField(keys: ["full name", "name"], value: settings.fullName),
            ProfileField(keys: ["email", "e-mail"], value: settings.email),
            ProfileField(keys: ["phone", "mobile", "telephone"], value: settings.phone),
            ProfileField(keys: ["company", "organization", "organisation"], value: settings.company),
            ProfileField(keys: ["website", "url"], value: settings.website),
            ProfileField(keys: ["address", "street"], value: settings.address),
            ProfileField(keys: ["city", "town"], value: settings.city),
            ProfileField(keys: ["state", "province", "region"], value: settings.state),
            ProfileField(keys: ["country"], value: settings.country),
            ProfileField(keys: ["zip", "postal"], value: settings.postalCode)
        ].filter { $0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false }
    }
}

struct ProfileField {
    let keys: [String]
    let value: String

    var coreField: FormProfileField {
        FormProfileField(keys: keys, value: value)
    }
}

struct UserProfileSettings: Codable, Equatable {
    var fullName = ""
    var firstName = ""
    var lastName = ""
    var email = ""
    var phone = ""
    var company = ""
    var website = ""
    var address = ""
    var city = ""
    var state = ""
    var country = ""
    var postalCode = ""

    init() {}

    init(form: AppSettingsForm) {
        fullName = form.fullName
        firstName = form.firstName
        lastName = form.lastName
        email = form.email
        phone = form.phone
        company = form.company
        website = form.website
        address = form.address
        city = form.city
        state = form.state
        country = form.country
        postalCode = form.postalCode
    }

    func applying(to form: inout AppSettingsForm) {
        form.fullName = fullName
        form.firstName = firstName
        form.lastName = lastName
        form.email = email
        form.phone = phone
        form.company = company
        form.website = website
        form.address = address
        form.city = city
        form.state = state
        form.country = country
        form.postalCode = postalCode
    }
}
