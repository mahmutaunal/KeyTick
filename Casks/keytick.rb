cask "keytick" do
  version "1.2.0"
  sha256 "0000000000000000000000000000000000000000000000000000000000000000"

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
