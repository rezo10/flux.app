import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    
    // Uygulama ilk açıldığında APNs token'ını almak için zorlayıcı native tetikleme.
    // Bu, Firebase'in getToken() yaparken uygulamanın açılışta donmasını (deadlock) tamamen engeller.
    application.registerForRemoteNotifications()
    
    GeneratedPluginRegistrant.register(with: self)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
