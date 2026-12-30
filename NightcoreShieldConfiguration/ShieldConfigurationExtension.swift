import Foundation
import ManagedSettings
import ManagedSettingsUI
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

        let indigo = UIColor(red: 0.09, green: 0.07, blue: 0.22, alpha: 1)
        let symbol = UIImage(
            systemName: "moon.stars.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 56)
        )
        return ShieldConfiguration(
            backgroundBlurStyle: .systemChromeMaterialDark,
            backgroundColor: indigo,
            icon: symbol?.withTintColor(.white, renderingMode: .alwaysOriginal),
            title: ShieldConfiguration.Label(text: content.title, color: .white),
            subtitle: ShieldConfiguration.Label(text: content.subtitle, color: .white),
            primaryButtonLabel: ShieldConfiguration.Label(text: content.primary, color: .white),
            primaryButtonBackgroundColor: .systemIndigo,
            secondaryButtonLabel: content.secondary.map { ShieldConfiguration.Label(text: $0, color: .white) }
        )
    }
}
