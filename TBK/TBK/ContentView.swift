import Foundation
import SwiftUI
import UIKit



struct ContentView: View {
    @State private var customerNumber = ""
    @State private var password = ""
    @State private var loginError: String?
    @State private var isSigningIn = false
    @State private var session: BankSession?
    @State private var accounts: [BankAccount] = []

    var body: some View {
        NavigationStack {
            if let session {
                AccountDetailsView(
                    session: session,
                    accounts: $accounts,
                    onSignOut: signOut
                )
            } else {
                loginPage
            }
        }
        .tint(.forestGreen)
    }

    //Login layout

    private var loginPage: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 24)

                    Image("BankLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 140, height: 140)
                        .accessibilityLabel("Bank logo")

                    Spacer(minLength: 32)

                    loginForm
                        .frame(maxWidth: 420)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 72)
                }
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(PageBackground())
        .toolbar(.hidden, for: .navigationBar)
    }

    private var loginForm: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Sign in")
                .font(.largeTitle.weight(.bold))
                .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 8) {
                Text("Customer number")
                    .font(.subheadline.weight(.medium))
                    .accessibilityHidden(true)

                TextField("Enter your customer number", text: $customerNumber)
                    .accessibilityLabel("Customer number")
                    .keyboardType(.numberPad)
                    .textContentType(.username)
                    .loginFieldStyle()
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Password")
                    .font(.subheadline.weight(.medium))
                    .accessibilityHidden(true)

                SecureField("Enter your password", text: $password)
                    .accessibilityLabel("Password")
                    .textContentType(.password)
                    .loginFieldStyle()
            }

            if let loginError {
                Text(loginError)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            Button {
                Task { await signIn() }
            } label: {
                Text(isSigningIn ? "Signing in…" : "Sign In")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .disabled(isSigningIn || customerNumber.isEmpty || password.isEmpty)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @MainActor
    private func signIn() async {
        guard !isSigningIn else { return }

        let number = customerNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        guard number.range(
            of: "^[1-9][0-9]{8}$",
            options: .regularExpression
        ) != nil else {
            loginError = "Enter a 9-digit customer number."
            return
        }

        isSigningIn = true
        loginError = nil
        defer { isSigningIn = false }

        do {
            let result = try await BankAPI.signIn(
                customerNumber: number,
                password: password
            )
            accounts = result.accounts
            password = ""
            session = result.session
        } catch BankAPIError.invalidCredentials {
            loginError = "Check your customer number and password."
        } catch BankAPIError.invalidLoginInput {
            loginError = "Check your customer number and password length."
        } catch {
            loginError = "Couldn’t load your accounts. Check that Express is running and try again."
        }
    }

    private func signOut() {
        session = nil
        accounts = []
        password = ""
        loginError = nil
    }
}

// Account Details screen

private struct AccountDetailsView: View {
    let session: BankSession
    @Binding var accounts: [BankAccount]
    let onSignOut: () -> Void

    @State private var selectedIndex = 0
    @State private var isEditing = false
    @State private var nicknameDraft = ""
    @State private var isSavingNickname = false
    @State private var nicknameError: String?

    private var trimmedNickname: String {
        nicknameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var nicknameIsTooLong: Bool {
        trimmedNickname.unicodeScalars.count > 255
    }

    var body: some View {
        Form {
            if accounts.indices.contains(selectedIndex) {
                let account = accounts[selectedIndex]


                if accounts.count > 1 {
                    Section {
                        Picker("Switch account", selection: $selectedIndex) {
                            ForEach(accounts.indices, id: \.self) { index in
                                Text(accounts[index].accountNumber).tag(index)
                            }
                        }
                        .disabled(isEditing)
                    }
                }

                Section {
                    balanceCard(for: account)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                Section("Account information") {
                    LabeledContent("Customer number", value: session.customerNumber)
                    LabeledContent("Account number", value: account.accountNumber)
                }

                nicknameSection(for: account)
            } else {
                Text("No accounts available.")
                    .foregroundStyle(.secondary)
            }
        }
        .scrollContentBackground(.hidden)
        .background(PageBackground())
        .navigationTitle("Account Details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            Button("Sign Out", action: onSignOut)
                .disabled(isSavingNickname)
        }
    }

    private func balanceCard(for account: BankAccount) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let nickname = account.nickname, !nickname.isEmpty {
                Text(nickname)
                    .font(.headline)
            }

            Text("Balance")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.85))

            Text(account.balance, format: .currency(code: "KWD"))
                .font(.largeTitle.weight(.semibold))
                .monospacedDigit()
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(22)
        .background(Color.forestGreen, in: RoundedRectangle(cornerRadius: 20))
    }

    private func nicknameSection(for account: BankAccount) -> some View {
        Section("Nickname") {
            if isEditing {
                TextField("Enter a nickname", text: $nicknameDraft)
                    .accessibilityLabel("Account nickname")
                    .disabled(isSavingNickname)

                if nicknameIsTooLong {
                    Text("Use 255 characters or fewer.")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                if let nicknameError {
                    Text(nicknameError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                Button(isSavingNickname ? "Saving…" : "Save nickname") {
                    Task { await saveNickname(for: account.accountNumber) }
                }
                .disabled(isSavingNickname || nicknameIsTooLong)

                Button("Cancel", role: .cancel) {
                    isEditing = false
                    nicknameError = nil
                }
                .disabled(isSavingNickname)
            } else {
                let nickname = account.nickname ?? ""
                Text(nickname.isEmpty ? "No nickname set" : nickname)

                Button("Edit nickname") {
                    nicknameDraft = nickname
                    nicknameError = nil
                    isEditing = true
                }
            }
        }
    }

    @MainActor
    private func saveNickname(for accountNumber: String) async {
        guard !isSavingNickname, !nicknameIsTooLong else { return }

        isSavingNickname = true
        nicknameError = nil
        defer { isSavingNickname = false }

        do {
            let updatedAccount = try await BankAPI.saveNickname(
                trimmedNickname,
                accountNumber: accountNumber,
                token: session.token
            )

            if let index = accounts.firstIndex(where: { $0.accountNumber == accountNumber }) {
                accounts[index] = updatedAccount
            }

            isEditing = false
        } catch BankAPIError.sessionExpired {
            nicknameError = "Your session expired. Sign out and sign in again."
        } catch {
            nicknameError = "Couldn’t save the nickname. Please try again."
        }
    }
}

// API models

private struct BankAccount: Decodable {
    let customerNumber: Int
    let accountNumber: String
    let balance: Double
    let nickname: String?
}

private struct LoginResponse: Decodable {
    let token: String
}

private struct BankSession {
    let customerNumber: String
    let token: String
}

private enum BankAPIError: Error {
    case invalidCredentials
    case invalidLoginInput
    case sessionExpired
    case unexpectedResponse
}

// Express API client

private enum BankAPI {
    private static let baseURL = URL(string: "http://127.0.0.1:3000")!

    static func signIn(
        customerNumber: String,
        password: String
    ) async throws -> (session: BankSession, accounts: [BankAccount]) {
        // POST /login 
        var loginRequest = URLRequest(url: baseURL.appendingPathComponent("login"))
        loginRequest.httpMethod = "POST"
        loginRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        loginRequest.httpBody = try JSONEncoder().encode([
            "customer_number": customerNumber,
            "password": password
        ])

        let login: LoginResponse = try await send(loginRequest, isLogin: true)

        // GET /accounts 
        var accountsRequest = URLRequest(url: baseURL.appendingPathComponent("accounts"))
        accountsRequest.setValue("Bearer \(login.token)", forHTTPHeaderField: "Authorization")

        let accounts: [BankAccount] = try await send(accountsRequest)
        let verifiedNumber = accounts.first.map { String($0.customerNumber) } ?? customerNumber
        let session = BankSession(customerNumber: verifiedNumber, token: login.token)
        return (session, accounts)
    }

    static func saveNickname(
        _ nickname: String,
        accountNumber: String,
        token: String
    ) async throws -> BankAccount {
        // PATCH
        let url = baseURL
            .appendingPathComponent("accounts")
            .appendingPathComponent(accountNumber)

        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(["nickname": nickname])

        return try await send(request)
    }

    private static func send<Value: Decodable>(
        _ request: URLRequest,
        isLogin: Bool = false
    ) async throws -> Value {
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode

        if status == 401 {
            throw isLogin ? BankAPIError.invalidCredentials : BankAPIError.sessionExpired
        }

        if isLogin && status == 400 {
            throw BankAPIError.invalidLoginInput
        }

        guard status == 200 else {
            throw BankAPIError.unexpectedResponse
        }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(Value.self, from: data)
    }
}

// Styles

private extension Color {
    static let forestGreen = Color(red: 0.09, green: 0.25, blue: 0.20)
}

private struct PageBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        (colorScheme == .dark
            ? Color(uiColor: .systemGroupedBackground)
            : Color(red: 0.97, green: 0.96, blue: 0.93))
            .ignoresSafeArea()
    }
}

private extension View {
    func loginFieldStyle() -> some View {
        padding(14)
            .background(
                Color(uiColor: .secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 12)
            )
    }
}
