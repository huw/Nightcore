#!/bin/sh
# Xcode Cloud cannot show the "trust this plugin" prompt, so skip it for SwiftLint.
# "Validatation" is how Apple spells this key.
defaults write com.apple.dt.Xcode IDESkipPackagePluginFingerprintValidatation -bool YES
