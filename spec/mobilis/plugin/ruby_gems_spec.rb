# frozen_string_literal: true

require "spec_helper"
require "tmpdir"

RSpec.describe Mobilis::Plugin::RubyGems do
  it "declares all dependencies before one install per Rails consumer" do
    accounts = build(:rails_node, name: "accounts")
    accounts.add_gem("rack", version: "~> 3")
    shared_gem = accounts.local_gem("shared-library", require_name: "shared/library")
    billing = build(:rails_node, name: "billing")
    billing.use_local_gem(shared_gem)
    manifest = build(:manifest, system: build(:system, nodes: [accounts, billing]))
    plugin = described_class.new(manifest)
    builder = instance_double(Mobilis::Plugin::RailsBuilder)
    allow(plugin).to receive(:rails_builder).and_return(builder)
    allow(plugin).to receive(:commit_all)

    Dir.mktmpdir do |dir|
      directory = plugin.directory_service
      allow(directory).to receive(:project_dir) { |node| File.join(dir, node.name) }
      %w[accounts billing].each do |name|
        FileUtils.mkdir_p(File.join(dir, name))
        File.write(File.join(dir, name, "Gemfile"), "# preserve\ngem 'rack'\n")
      end
      expect(builder).to receive(:container_run_for).with(kind_of(Mobilis::Realized::Rails), "bundle install").twice do |node, _|
        gemfile = File.read(File.join(dir, node.name, "Gemfile"))
        expect(gemfile).to include("# preserve", 'gem "shared-library", path: "../localgems/shared-library", require: "shared/library"')
        if node.name == "accounts"
          expect(gemfile).to include("gem 'rack', \"~> 3\"")
        else
          expect(gemfile).to include("gem 'rack'\n")
        end
      end
      plugin.hook_after_services_written
      %w[accounts billing].each do |name|
        expect(GAST.parse_file(File.join(dir, name, "Gemfile")).gems.map(&:name)).to eq(%w[rack shared-library])
      end
    end
  end
end
