cask "akouo" do
  version "1.1.0"
  sha256 "de0a725df487c7345f41e10c51669acf176bfd53098f36d91c07635ccee851a6"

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
