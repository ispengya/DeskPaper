import CryptoKit
import Foundation

let args = CommandLine.arguments
let package = try Data(contentsOf:URL(fileURLWithPath:args[1]),options:.mappedIfSafe)
guard let signature = Data(base64Encoded:args[2]), let key = Data(base64Encoded:args[3]),
      try Curve25519.Signing.PublicKey(rawRepresentation:key).isValidSignature(signature,for:package) else {
    print("Update signature does not match the application public key")
    exit(1)
}
print("Verified update against the DeskPaper public key")
