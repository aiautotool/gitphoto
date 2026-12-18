import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  private var shield: UIView?
  override func sceneWillResignActive(_ scene: UIScene) {
    super.sceneWillResignActive(scene)
    guard shield == nil, let window = (scene as? UIWindowScene)?.windows.first(where: { $0.isKeyWindow }) else { return }
    let cover = UIView(frame: window.bounds)
    cover.backgroundColor = .systemBackground
    cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    let icon = UIImageView(image: UIImage(systemName: "lock.fill"))
    icon.frame = CGRect(x: 0, y: 0, width: 40, height: 48)
    icon.center = cover.center
    icon.tintColor = .systemTeal
    cover.addSubview(icon)
    window.addSubview(cover)
    shield = cover
  }
  override func sceneDidBecomeActive(_ scene: UIScene) {
    shield?.removeFromSuperview()
    shield = nil
    super.sceneDidBecomeActive(scene)
  }
}
