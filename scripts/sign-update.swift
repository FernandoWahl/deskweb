#!/usr/bin/swift
// Assina as atualizações do DeskWeb (Ed25519). O app só instala sozinho o que foi assinado com esta chave.
// Uso: scripts/sign-update.swift key            cria a chave no Keychain, se não houver, e mostra a pública
//      scripts/sign-update.swift <arquivo> ...  grava <arquivo>.sig ao lado de cada um
// A chave privada fica só no Keychain (deskweb-updates / ed25519) e nunca é mostrada. Guarde uma cópia: sem ela, quem já tem
// o app não recebe mais atualizações com um clique. Para copiar para o 1Password:
//   security find-generic-password -s deskweb-updates -a ed25519 -w | pbcopy
import CryptoKit
import Foundation

func fail(_ text: String) -> Never {
    FileHandle.standardError.write(Data("ERRO: \(text)\n".utf8))
    exit(1)
}

/// Pela entrada padrão (`security -i`), a chave não aparece na lista de processos.
func security(_ arguments: [String], input: String? = nil) -> (status: Int32, output: String) {
    let process = Process(), output = Pipe(), pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
    process.arguments = arguments
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    process.standardInput = pipe
    do { try process.run() } catch { fail("\(error)") }
    if let input { pipe.fileHandleForWriting.write(Data(input.utf8)) }
    try? pipe.fileHandleForWriting.close()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (process.terminationStatus, String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
}

func storedKey() -> Curve25519.Signing.PrivateKey? {
    let found = security(["find-generic-password", "-s", "deskweb-updates", "-a", "ed25519", "-w"])
    if found.status == 44 { return nil } // não existe
    guard found.status == 0 else { fail("o Keychain não liberou a chave (código \(found.status)).") }
    guard let data = Data(base64Encoded: found.output), let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: data) else {
        fail("a chave do Keychain está ilegível. Não crie outra por cima: recupere a cópia.")
    }
    return key
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard let first = arguments.first else { fail("uso: sign-update.swift key | <arquivo> ...") }

if first == "key" {
    if storedKey() == nil {
        let secret = Curve25519.Signing.PrivateKey().rawRepresentation.base64EncodedString()
        _ = security(["-i"], input: "add-generic-password -s deskweb-updates -a ed25519 -l \"DeskWeb: assinatura das atualizações\" -w \"\(secret)\"\n")
    }
    guard let key = storedKey() else { fail("não consegui gravar no Keychain.") }
    print(key.publicKey.rawRepresentation.base64EncodedString())
    exit(0)
}

guard let key = storedKey() else { fail("sem a chave no Keychain. Traga a cópia ou rode: scripts/sign-update.swift key") }
let plist = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../Resources/Info.plist")
guard NSDictionary(contentsOf: plist)?["DeskWebUpdateKey"] as? String == key.publicKey.rawRepresentation.base64EncodedString() else {
    fail("a chave do Keychain não é a que o app confere (DeskWebUpdateKey no Info.plist).")
}
for path in arguments {
    let file = URL(fileURLWithPath: path)
    do {
        let hash = SHA256.hash(data: try Data(contentsOf: file)).map { String(format: "%02x", $0) }.joined()
        let signature = try key.signature(for: Data("\(file.lastPathComponent)\n\(hash)\n".utf8))
        try (signature.base64EncodedString() + "\n").write(toFile: path + ".sig", atomically: true, encoding: .utf8)
        print("assinado: \(file.lastPathComponent)")
    } catch {
        fail("\(file.lastPathComponent): \(error.localizedDescription)")
    }
}
