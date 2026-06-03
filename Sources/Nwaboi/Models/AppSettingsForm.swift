import Foundation

struct AppSettingsForm: Equatable {
    var openAIAPIKey = ""
    var openAIModel = "gpt-4.1-mini"
    var openAIComputerModel = "gpt-5.5"
    var supportUploadEndpoint = ""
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

    var configuredProfileFieldCount: Int {
        [
            fullName, firstName, lastName, email, phone, company, website,
            address, city, state, country, postalCode
        ].filter { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false }.count
    }
}
