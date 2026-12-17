cask "akouo" do
  version "0.2.0"
  sha256 "65660cc0a48b2cdc653368b53151666426c1898782d5746d1931390bba602127"

  url "https://github.com/ayush-343/akouo/releases/download/v#{version}/Akouo-#{version}.dmg"
  name "Akouo"
  desc "Open-source, open-weights, 100% on-device macOS dictation"
  homepage "https://github.com/ayush-343/akouo"

  depends_on arch: :arm64
  depends_on macos: ">= :sonoma"

  app "Akouo.app"

  zap trash: [
    "~/Library/Application Support/Akouo",
    "~/Library/Preferences/dev.akouo.app.plist",
  ]
end
