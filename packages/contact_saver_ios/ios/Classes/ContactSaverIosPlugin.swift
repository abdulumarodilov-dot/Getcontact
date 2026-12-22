import Contacts
import ContactsUI
import Flutter
import UIKit

/// Tizimning «Yangi kontakt» oynasini to'ldirilgan holda ochadi.
/// Saqlashni foydalanuvchining o'zi tasdiqlaydi.
///
/// "save" javoblari: "saved", "cancelled", "denied", "failed".
public class ContactSaverIosPlugin: NSObject, FlutterPlugin, CNContactViewControllerDelegate {

  private let store = CNContactStore()

  /// Oyna ochiq turganda Dart kutayotgan javob. Bir marta chaqiriladi.
  private var pending: FlutterResult?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "getcontact/contacts", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(ContactSaverIosPlugin(), channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "save" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard pending == nil else {
      result("cancelled")  // oyna allaqachon ochiq
      return
    }
    pending = result
    let contact = Self.makeContact(call.arguments as? [String: Any] ?? [:])

    // Birinchi marta tizim ruxsat so'raydi. iOS 18 dagi «faqat tanlangan
    // kontaktlar» ruxsati ham yetarli — yangi kontakt qo'shsa bo'ladi.
    store.requestAccess(for: .contacts) { granted, _ in
      DispatchQueue.main.async {
        if granted {
          self.present(contact)
        } else {
          self.finish("denied")
        }
      }
    }
  }

  private static func makeContact(_ args: [String: Any]) -> CNMutableContact {
    let contact = CNMutableContact()
    contact.familyName = args["family"] as? String ?? ""
    contact.givenName = args["given"] as? String ?? ""
    contact.middleName = args["middle"] as? String ?? ""
    contact.phoneNumbers = [
      CNLabeledValue(
        label: CNLabelPhoneNumberMobile,
        value: CNPhoneNumber(stringValue: args["phone"] as? String ?? ""))
    ]
    if let y = args["year"] as? Int, let m = args["month"] as? Int, let d = args["day"] as? Int {
      var date = DateComponents()
      date.calendar = Calendar(identifier: .gregorian)
      date.year = y
      date.month = m
      date.day = d
      contact.birthday = date
    }
    return contact
  }

  private func present(_ contact: CNContact) {
    guard let top = Self.topViewController() else {
      finish("failed")
      return
    }
    let form = CNContactViewController(forNewContact: contact)
    form.contactStore = store
    form.delegate = self

    let nav = UINavigationController(rootViewController: form)
    // Pastga surib yopilsa delegate chaqirilmaydi va Dart javobsiz qolardi —
    // oyna faqat «Готово» yoki «Отменить» bilan yopiladi.
    nav.isModalInPresentation = true
    top.present(nav, animated: true)
  }

  public func contactViewController(
    _ viewController: CNContactViewController, didCompleteWith contact: CNContact?
  ) {
    viewController.dismiss(animated: true)
    finish(contact == nil ? "cancelled" : "saved")
  }

  private func finish(_ value: String) {
    let reply = pending
    pending = nil
    reply?(value)
  }

  private static func topViewController() -> UIViewController? {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
    var top = (windows.first { $0.isKeyWindow } ?? windows.first)?.rootViewController
    while let next = top?.presentedViewController, !next.isBeingDismissed {
      top = next
    }
    return top
  }
}
