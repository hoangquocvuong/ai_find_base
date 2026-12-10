import Flutter
import UIKit
import StoreKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "basecoc/storekit",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    if #available(iOS 15.0, *) {
      let store = TokenStore()
      channel.setMethodCallHandler { call, result in
        Task { @MainActor in await store.handle(call, result) }
      }
    } else {
      channel.setMethodCallHandler { _, result in
        result(FlutterError(code: "IOS_VERSION", message: "Purchases require iOS 15 or later.", details: nil))
      }
    }
  }
}

@available(iOS 15.0, *)
@MainActor
private final class TokenStore {
  private let ids = Set([3, 5, 12, 30].map { "basecoc_tokens_\($0)" })

  func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) async {
    do {
      let args = call.arguments as? [String: String] ?? [:]
      switch call.method {
      case "products":
        let products = try await Product.products(for: ids)
        result(Dictionary(uniqueKeysWithValues: products.filter {
          $0.type == .consumable
        }.map { ($0.id, $0.displayPrice) }))
      case "buy":
        guard let id = args["sku"], ids.contains(id),
              let token = UUID(uuidString: args["account"] ?? ""),
              let product = try await Product.products(for: [id]).first,
              product.type == .consumable else {
          result(["status": "unavailable"])
          return
        }
        switch try await product.purchase(options: [.appAccountToken(token)]) {
        case .success(let verification):
          if case .verified(let transaction) = verification {
            result(payload(transaction, verification))
          } else {
            result(["status": "unverified"])
          }
        case .pending:
          result(["status": "pending"])
        case .userCancelled:
          result(["status": "cancelled"])
        @unknown default:
          result(["status": "unavailable"])
        }
      case "unfinished":
        var items: [[String: String]] = []
        for await verification in Transaction.unfinished {
          if case .verified(let transaction) = verification,
             ids.contains(transaction.productID) {
            items.append(payload(transaction, verification))
          }
        }
        result(items)
      case "finish":
        guard let id = UInt64(args["id"] ?? "") else {
          result(false)
          return
        }
        for await verification in Transaction.unfinished {
          if case .verified(let transaction) = verification,
             transaction.id == id, ids.contains(transaction.productID) {
            await transaction.finish()
            result(true)
            return
          }
        }
        result(false)
      default:
        result(FlutterMethodNotImplemented)
      }
    } catch {
      result(FlutterError(code: "STOREKIT_ERROR", message: "App Store request failed.", details: nil))
    }
  }

  private func payload(
    _ transaction: Transaction, _ verification: VerificationResult<Transaction>
  ) -> [String: String] {
    [
      "status": "verified",
      "id": String(transaction.id),
      "account": transaction.appAccountToken?.uuidString.lowercased() ?? "",
      "signed": verification.jwsRepresentation
    ]
  }
}
