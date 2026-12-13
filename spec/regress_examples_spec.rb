# frozen_string_literal: true

require "spec_helper"
load File.expand_path("../../scripts/regress_examples", __dir__)

RSpec.describe ExampleRegression do
  let(:runner) { described_class.allocate }
  let(:log) { StringIO.new }

  it "removes ordinary workspaces without Docker" do
    workspace = Dir.mktmpdir("mobilis-regression-")
    expect(runner).not_to receive(:execute)
    expect(runner.send(:dispose_workspace, {}, workspace, log).last[:success]).to be(true)
    expect(File.exist?(workspace)).to be(false)
  ensure
    FileUtils.remove_entry_secure(workspace) if workspace && File.exist?(workspace)
  end

  it "falls back to a restricted cleanup container on ownership errors" do
    workspace = Dir.mktmpdir("mobilis-regression-")
    allow(FileUtils).to receive(:remove_entry_secure).with(workspace).and_raise(Errno::EPERM)
    expect(runner).to receive(:execute) do |_env, argv, directory, _log|
      expect(directory).to eq(File.realpath(workspace))
      expect(argv).to include("--network", "none", "--read-only", "--cap-drop", "ALL")
      expect(argv).to include("type=bind,source=#{File.realpath(workspace)},target=/workspace,bind-propagation=rprivate")
      expect(argv).not_to include("--privileged")
      expect(File.read(File.join(workspace, argv.last))).to eq(argv.last)
      allow(FileUtils).to receive(:remove_entry_secure).with(workspace).and_call_original
      {success: true}
    end
    expect(runner.send(:dispose_workspace, {}, workspace, log).all? { |step| step[:success] }).to be(true)
    expect(File.exist?(workspace)).to be(false)
  ensure
    FileUtils.remove_entry_secure(workspace) if workspace && File.exist?(workspace)
  end

  it "retains the workspace when container cleanup fails" do
    workspace = Dir.mktmpdir("mobilis-regression-")
    allow(FileUtils).to receive(:remove_entry_secure).with(workspace).and_raise(Errno::EACCES)
    allow(runner).to receive(:execute).and_return({success: false})
    result = runner.send(:dispose_workspace, {}, workspace, log)
    expect(result.last).to include(success: false, workspace: workspace)
    expect(File.directory?(workspace)).to be(true)
  ensure
    allow(FileUtils).to receive(:remove_entry_secure).with(workspace).and_call_original if workspace
    FileUtils.remove_entry_secure(workspace) if workspace && File.exist?(workspace)
  end
end
