# frozen_string_literal: true

require "spec_helper"

RSpec.describe Mobilis::Base::ServiceWriter do
  let(:writer_class) do
    Class.new(described_class) do
      def write_scaffold
        File.write("app.py", "default")
      end
    end
  end

  it "materializes declared files once, after scaffolding" do
    model = Mobilis::Model::File.new("app.py", "declared")
    node = double("node", name: "verifier")
    allow(node).to receive(:each_model_of_type).with(Mobilis::Model::File).and_return([model].each)
    writer = writer_class.new(nil, nil, node)
    Dir.mktmpdir do |directory|
      Dir.chdir(directory) do
        expect(model).to receive(:write_file).once.and_call_original
        writer.write
        expect(File.read("app.py")).to eq("declared")
      end
    end
  end

  it "rejects duplicate normalized paths before scaffolding" do
    models = [Mobilis::Model::File.new("app.py", "one"),
              Mobilis::Model::File.new("./app.py", "two")]
    node = double("node", name: "verifier")
    allow(node).to receive(:each_model_of_type).with(Mobilis::Model::File).and_return(models.each)
    writer = writer_class.new(nil, nil, node)
    Dir.mktmpdir do |directory|
      Dir.chdir(directory) do
        expect(writer).not_to receive(:write_scaffold)
        expect { writer.write }.to raise_error(ArgumentError, /Duplicate declared files/)
      end
    end
  end
end

RSpec.describe Mobilis::Generation::Browser do
  it "rejects explicit empty checkpoints but allows an unchanged final sweep" do
    Dir.mktmpdir do |directory|
      service = double("directory service", generate_root: directory)
      manifest = double("manifest", directory_service: service)
      steps = []
      browser = described_class.new(manifest, on_checkpoint: ->(*args) { steps << args })
      expect { browser.commit("empty") }.to raise_error(/Empty generation checkpoint/)
      File.write(File.join(directory, "app.py"), "content")
      browser.commit("initial")
      expect { browser.commit("duplicate") }.to raise_error(/Empty generation checkpoint/)
      browser.finish
      expect(steps.size).to eq(1)
    end
  end
end
