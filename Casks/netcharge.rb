cask "netcharge" do
  version "0.1.7-build.7"
  sha256 "01bdda945a81df59e3e3c4dc62dae7e26a34abd6af5290adcf915ea67e3069e6"

  url "https://github.com/mohuwamg/NetCharge/releases/download/v#{version}/NetCharge-macOS-arm64.dmg"
  name "NetCharge"
  desc "Menu bar network speed and battery charge limit control"
  homepage "https://github.com/mohuwamg/NetCharge"

  depends_on arch: :arm64
  depends_on macos: :ventura

  app "NetCharge.app"
end
