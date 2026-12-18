cask "akouo" do
  version "1.2.0"
  sha256 "44ee68416db9b7b937843057e17821ef3e98c27c569d9ffbbdc01cd76fcbb8b2"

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
