cask "keytick" do
  version "1.2.0"
  sha256 "aadf45126bfda1c684b9c53137bfa0d7c342e1254cd641c8b23d46fc7ad8fd23"

  url "https://github.com/mahmutaunal/KeyTick/releases/download/v#{version}/KeyTick-#{version}.dmg"
  name "KeyTick"
  desc "Menu bar 2FA/TOTP authenticator"
  homepage "https://github.com/mahmutaunal/KeyTick"

  depends_on macos: ">= :sonoma"
  depends_on arch: :arm64

  app "KeyTick.app"

  uninstall quit: "com.alpwarestudio.KeyTick"

  # The Keychain entry is deliberately left alone: deleting it would destroy 2FA secrets.
  zap trash: "~/Library/Preferences/com.alpwarestudio.KeyTick.plist"
end
