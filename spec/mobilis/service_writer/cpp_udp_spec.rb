require "spec_helper"
require "tmpdir"

RSpec.describe Mobilis::ServiceWriter::CppUDP do
  it "preserves TCP and UDP mappings on the same host port" do
    ports = Mobilis::Compose::Ports.new
    ports.add(Mobilis::Primitives::PortMap.new(12333, 12333))
    ports.add(Mobilis::Primitives::PortMap.new(12333, 12333, protocol: "udp"))
    expect(ports.as_json).to eq(["12333:12333", "12333:12333/udp"])
  end

  it "generates a named executable and UDP publication with environment configuration" do
    system = Mobilis::System.new("native")
    dsl = Mobilis::DSL::DSLContext.new(system)
    dsl.cpp_udp("room", executable: "roomserver", port: 12333, publish_port: true,
                project_files: {"CMakeLists.txt" => "project(room)\n"},
                variables: {"PLAYER_NAME" => "MelX"}, health_command: "test -f /tmp/ready")
    env = Mobilis::RealizedEnv.new(system, Mobilis::ExecutionEnvironment.new(:test))
    node = env.realized_node_by_name("room")
    expect(node.internal_url).to eq("udp://room:12333")
    expect(node.compose_ports.as_json.first).to end_with(":12333/udp")
    expect(node.has_healthcheck?).to be(true)
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        described_class.new(nil, env, node).write
        expect(File.read("Dockerfile")).to include("EXPOSE 12333/udp", "CMD [\"/usr/local/bin/roomserver\"]")
      end
    end
  end
end
