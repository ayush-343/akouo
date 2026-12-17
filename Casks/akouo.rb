cask "akouo" do
  version "1.0.0"
  sha256 "37973ddfe79ce1de8f03f5a5f6af8fcc940241657cc9dafa09fc12c594ef334e"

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
