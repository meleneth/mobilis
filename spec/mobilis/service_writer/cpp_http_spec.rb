# frozen_string_literal: true

require "spec_helper"
require "tmpdir"

RSpec.describe Mobilis::ServiceWriter::CppHTTP do
  [false, true].each do |database|
    it "generates C++ HTTP with PostgreSQL=#{database}" do
      system = Mobilis::System.new("native")
      dsl = Mobilis::DSL::DSLContext.new(system)
      api = dsl.cpp_http("engine")
      dsl.connect(from: api, to: dsl.postgres("store")) if database
      env = Mobilis::RealizedEnv.new(system, Mobilis::ExecutionEnvironment.new(:test))
      node = env.realized_node_by_name(api.name)
      Dir.mktmpdir do |dir|
        Dir.chdir(dir) do
          described_class.new(nil, env, node).write
          source = File.read("src/main.cpp")
          expect(source).to include('server.Get("/health"', 'server.Get("/ready"')
          expect(source.include?('std::getenv("DATABASE_URL")')).to eq(database)
          expect(source.include?('"SELECT 1"')).to eq(database)
          expect(File.read("CMakeLists.txt").include?("PostgreSQL::PostgreSQL")).to eq(database)
          expect(File.read("Dockerfile").include?("libpq-dev")).to eq(database)
          expect(File.read("Dockerfile").include?("libpq5")).to eq(database)
          expect(node.has_healthcheck?).to be(true)
          expect(node.env_vars_for_env_file.map(&:env_repr).any? { |entry| entry.start_with?("ENGINE_DATABASE_URL=") }).to eq(database)
        end
      end
    end
  end
end
