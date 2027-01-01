cask "keytick" do
  version "1.2.1"
  sha256 "1f2b11654ffbcd4a5cf3c0f57a9353d1f94601f466bb1853ab29179a6da45937"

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
