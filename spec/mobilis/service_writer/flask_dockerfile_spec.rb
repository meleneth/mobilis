require "spec_helper"
require "tmpdir"

RSpec.describe Mobilis::ServiceWriter::Flask do
  [false, true].each do |kafka|
    it "generates the ordered Dockerfile instructions with kafka=#{kafka}" do
      node = double("flask node")
      allow(node).to receive(:connected_nodes).with(Mobilis::Realized::Kafka).and_return(kafka ? [Object.new] : [])
      Dir.mktmpdir do |dir|
        Dir.chdir(dir) do
          described_class.new(nil, nil, node).write_Dockerfile
          document = DAST.parse_file("Dockerfile")
          stage = document.stage(0)
          expected = %w[WORKDIR COPY]
          expected += %w[COPY RUN] if kafka
          expected += %w[RUN COPY EXPOSE CMD]
          expect(stage.instructions.map(&:keyword)).to eq(expected)
          expect(document.to_source).to include("RUN pip install --no-cache-dir --requirement requirements.txt", 'CMD ["gunicorn","-w","4","-b","0.0.0.0:5000","app:app"]')
          expect(document.to_source.include?("kafka_python-3.0.11")).to eq(kafka)
        end
      end
    end
  end
end
