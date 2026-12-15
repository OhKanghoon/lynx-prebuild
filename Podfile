deployment_target = '15.0'
platform :ios, deployment_target

inhibit_all_warnings!
source 'https://github.com/lynx-family/Specs.git'
source 'https://cdn.cocoapods.org/'

lynx_version = File.read(File.join(__dir__, 'LYNX_VERSION')).strip

target 'LynxPrebuild' do
  use_frameworks! linkage: :static

  pod 'Lynx', path: 'official/Lynx.podspec'
  pod 'LynxDevtool', path: 'official/LynxDevtool.podspec'
  pod 'LynxServiceAPI', path: 'official/LynxServiceAPI.podspec'

  pod 'LynxService', lynx_version, subspecs: %w[Devtool]

  pod 'XElement', lynx_version, subspecs: %w[
    BlurView
    Input
    Overlay
    ScrollCoordinator
    Video
    ViewPager
    WebView
  ]
end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = deployment_target
    end
  end
end
