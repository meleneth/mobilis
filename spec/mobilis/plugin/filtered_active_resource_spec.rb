# frozen_string_literal: true

require "spec_helper"
require "open3"

RSpec.describe Mobilis::Plugin::FilteredActiveResource do
  it "writes the controller and route for an exposed Rails model" do
    program = <<~RUBY
      require "mobilis"

      system = Mobilis::DSL.build("example") do
        rails("accounts") do |service|
          service.add_rails_model("user_profile").filterable(:account_id)
        end
      end
      manifest = Mobilis::Manifest.new(system, suppress_plugins: true)
      def manifest.commit_all(_message); end

      Mobilis::Plugin::FilteredActiveResource.new(manifest).hook_after_services_written
    RUBY
    lib = File.expand_path("../../../lib", __dir__)

    Dir.mktmpdir do |directory|
      project = File.join(directory, "generate/accounts")
      FileUtils.mkdir_p(File.join(project, "config"))
      routes = File.join(project, "config/routes.rb")
      File.write(routes, "Rails.application.routes.draw do\nend\n")

      output, status = Open3.capture2e(RbConfig.ruby, "-I", lib, "-e", program, chdir: directory)

      expect(status).to be_success, output
      expect(File.read(File.join(project, "app/controllers/user_profiles_controller.rb")))
        .to include("class UserProfilesController", "UserProfile.where(filters.to_h)")
      expect(File.read(routes)).to include("resources :user_profiles")
    end
  end
end
