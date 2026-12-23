#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint rough_location.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'rough_location'
  s.version          = '0.1.0'
  s.summary          = 'What an app asks the device it runs on.'
  s.description      = <<-DESC
What an app asks the device it runs on.
                       DESC
  s.homepage         = 'https://github.com/recepteksi'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Recep Ekşi' => '' }

  s.source           = { :path => '.' }
  s.source_files = 'rough_location/Sources/rough_location/**/*.swift'

  # If your plugin requires a privacy manifest, for example if it collects user
  # data, update the PrivacyInfo.xcprivacy file to describe your plugin's
  # privacy impact, and then uncomment this line. For more information,
  # see https://developer.apple.com/documentation/bundleresources/privacy_manifest_files
  s.resource_bundles = {'rough_location_privacy' => ['rough_location/Sources/rough_location/PrivacyInfo.xcprivacy']}

  s.dependency 'FlutterMacOS'

  s.platform = :osx, '10.11'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.swift_version = '5.0'
end
