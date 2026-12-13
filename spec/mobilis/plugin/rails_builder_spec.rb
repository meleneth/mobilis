# frozen_string_literal: true

RSpec.describe Mobilis::Plugin::RailsBuilder do
  it "does not use root ids for builder user arguments" do
    builder = described_class.allocate

    expect(builder.host_user_id).not_to eq(0)
    expect(builder.host_group_id).not_to eq(0)
  end

  it "pins Bundler to the version bundled with the configured Ruby image" do
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        described_class.allocate.create_rails_builder_dockerfile

        expect(File.read("Dockerfile")).to include(
          "RUN gem install --version #{Mobilis::ContainerVersions::BUNDLER} bundler"
        )
        document = DAST.parse_file("Dockerfile")
        stage = document.stage(0)
        expect(stage.instructions_of(DAST::Arg).map(&:to_source)).to eq(["ARG USER_ID\n", "ARG GROUP_ID\n"])
        expect(stage.instructions_of(DAST::Env).size).to eq(4)
        expect(stage.user.identity.source).to eq("rubyuser")
        expect(stage.instructions_of(DAST::Run).fetch(1).lines.size).to be > 1
        expect(document.to_source).to include('ENV PATH="/tmp/bundle/bin:$PATH"', 'addgroup --gid $GROUP_ID rubyuser')
      end
    end
  end
end
