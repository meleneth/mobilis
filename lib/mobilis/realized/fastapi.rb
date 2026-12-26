# frozen_string_literal: true

module Mobilis
  module Realized
    class FastAPI < HTTPApplication
      Mobilis::Node::FastAPI.realized_class = self

      def initialize(env, node)
        raise ArgumentError, "FastAPI realization requires a FastAPI node" unless node.is_a?(Mobilis::Node::FastAPI)

        super
        if node.has_model_class?(Mobilis::Model::LocalPythonPackage)
          set_compose_build_context(".")
          compose[:build][:dockerfile] = "#{name}/Dockerfile"
        end
        if node.graphql_subgraph_name
          schema_path = "src/#{node.package_name}/graphql_schema.py"
          schema = node.models.find do |model|
            model.is_a?(Mobilis::Model::File) && model.path == schema_path
          end
          raise ArgumentError, "GraphQL schema source is missing for #{node.name}" unless schema

          set_healthcheck_command("python -c \"import urllib.request; urllib.request.urlopen('http://127.0.0.1:#{exposed_port_no}/health', timeout=2)\"",
                                  interval: "5s", timeout: "4s", retries: 20, start_period: "10s")
        end
      end

      def service_writer
        Mobilis::ServiceWriter::FastAPI
      end

      def after_all_nodes_realized
        super
        if !database && config_node.has_model_class?(Mobilis::Model::SQLAlchemy::Model)
          raise ArgumentError, "SQLAlchemy models require a PostgreSQL connection"
        end
      end
    end
  end
end
