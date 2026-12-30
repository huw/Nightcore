import Foundation
import ManagedSettings
import ManagedSettingsUI
import SwiftUI
import UIKit

/// How a shield looks. Reads stored state and never changes it.
class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        configuration(for: ShieldTarget(application: application.token), name: application.localizedDisplayName)
    }

    override func configuration(
        shielding application: Application,
        in category: ActivityCategory
    ) -> ShieldConfiguration {
        configuration(
            for: ShieldTarget(application: application.token, category: category.token),
            name: application.localizedDisplayName
        )
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        configuration(for: ShieldTarget(webDomain: webDomain.token), name: webDomain.domain)
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        configuration(
            for: ShieldTarget(category: category.token, webDomain: webDomain.token),
            name: webDomain.domain
        )
    }

    private func configuration(for target: ShieldTarget, name: String?) -> ShieldConfiguration {
        let results = ShieldEngine.rules(blocking: target)
        let content = ShieldText.content(
            for: results,
            name: name,
            facts: StateStore.read(),
            visit: ShieldEngine.visit(for: target)
        )
        let rules = results.map(\.rule.id.rawValue).joined(separator: " ")
        EventLog.write("shield configuration for \(target.kind): \(rules.isEmpty ? "no rules" : rules)")

        return ShieldConfiguration(
            backgroundBlurStyle: .systemChromeMaterialDark,
            backgroundColor: UIColor(Ultraviolet.darkBreak),
            icon: Self.icon,
            title: ShieldConfiguration.Label(text: content.title, color: .white),
            subtitle: ShieldConfiguration.Label(text: content.subtitle, color: .white),
            primaryButtonLabel: ShieldConfiguration.Label(text: content.primary, color: .white),
            primaryButtonBackgroundColor: UIColor(Ultraviolet.button),
            secondaryButtonLabel: content.secondary.map { ShieldConfiguration.Label(text: $0, color: .white) }
        )
    }

    /// The headphones with their gradient. Shields take a flat image, so it is drawn here.
    private static let icon: UIImage? = {
        guard let symbol = UIImage(named: "CatHeadphones")?.withRenderingMode(.alwaysTemplate) else {
            EventLog.write("shield configuration: the symbol is missing")
            return nil
        }
        let bounds = CGRect(x: 0, y: 0, width: 80, height: 80)
        return UIGraphicsImageRenderer(bounds: bounds).image { context in
            UIColor.black.setFill()
            symbol.draw(in: bounds)
            let colors = Ultraviolet.symbolColors.map { UIColor($0).cgColor } as CFArray
            let space = CGColorSpace(name: CGColorSpace.displayP3)
            guard let gradient = CGGradient(colorsSpace: space, colors: colors, locations: nil) else {
                return
            }
            // Only colours what the symbol already covers.
            context.cgContext.setBlendMode(.sourceIn)
            context.cgContext.drawLinearGradient(
                gradient,
                start: .zero,
                end: CGPoint(x: 0, y: bounds.maxY),
                options: []
            )
        }.withRenderingMode(.alwaysOriginal)
    }()
}
