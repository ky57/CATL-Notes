import SwiftUI
import UIKit

enum Brand {
    static let blue = Color(red: 8.0 / 255.0, green: 61.0 / 255.0, blue: 136.0 / 255.0)

    static let card = Color(uiColor: UIColor { traits in
        if traits.userInterfaceStyle == .dark {
            return UIColor(red: 22.0 / 255.0, green: 32.0 / 255.0, blue: 46.0 / 255.0, alpha: 0.94)
        }
        return UIColor(white: 1, alpha: 0.94)
    })

    static let field = Color(uiColor: UIColor { traits in
        if traits.userInterfaceStyle == .dark {
            return UIColor(red: 16.0 / 255.0, green: 24.0 / 255.0, blue: 36.0 / 255.0, alpha: 0.96)
        }
        return UIColor(white: 0.96, alpha: 0.96)
    })

    static let bar = Color(uiColor: UIColor { traits in
        if traits.userInterfaceStyle == .dark {
            return UIColor(red: 10.0 / 255.0, green: 16.0 / 255.0, blue: 26.0 / 255.0, alpha: 1)
        }
        return UIColor(white: 1, alpha: 0.96)
    })

    static let hairline = Color(uiColor: UIColor { traits in
        if traits.userInterfaceStyle == .dark {
            return UIColor(white: 1, alpha: 0.14)
        }
        return UIColor(red: 8.0 / 255.0, green: 40.0 / 255.0, blue: 90.0 / 255.0, alpha: 0.10)
    })

    static func applyChrome() {
        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = UIColor { traits in
            if traits.userInterfaceStyle == .dark {
                return UIColor(red: 10.0 / 255.0, green: 16.0 / 255.0, blue: 26.0 / 255.0, alpha: 1)
            }
            return UIColor(white: 1, alpha: 1)
        }
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab
    }
}
