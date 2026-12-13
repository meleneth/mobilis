require "spec_helper"
require "tmpdir"

RSpec.describe Mobilis::Base::ServiceWriter do
  it "stamps only the final stage and is byte-idempotent" do
    node = double("owned service", compose_build_context: ".", meta_project_name: "demo", name: "api")
    writer = described_class.new(nil, nil, node)
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        File.binwrite("Dockerfile", "FROM scratch AS build\r\nRUN echo hi\r\nFROM scratch\r\n")
        writer.write_image_ownership
        first = File.binread("Dockerfile")
        writer.write_image_ownership
        expect(File.binread("Dockerfile")).to eq(first)
        doc = DAST.parse(first)
        expect(doc.stage("build").instructions.map(&:keyword)).to eq(["RUN"])
        expect(doc.stage(1).instructions.map(&:keyword)).to eq(%w[LABEL LABEL LABEL])
        expect(first).to include("LABEL mobilis.project=\"demo\"\r\n", "LABEL mobilis.service=\"api\"\r\n")
      end
    end
  end

  it "does not access a Dockerfile for an upstream image" do
    node = double("upstream service", compose_build_context: nil)
    writer = described_class.new(nil, nil, node)
    expect(DAST).not_to receive(:parse_file)
    writer.write_image_ownership
  end
end
