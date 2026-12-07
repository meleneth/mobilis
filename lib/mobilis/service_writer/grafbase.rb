# frozen_string_literal: true

module Mobilis
  module ServiceWriter
    class Grafbase < Mobilis::Base::ServiceWriter
      def write
        File.write("Dockerfile", <<~DOCKER)
          FROM #{Mobilis::ContainerVersions::NODE}-slim
          RUN npm install --global grafbase@#{Mobilis::ContainerVersions::GRAFBASE_CLI}
          WORKDIR /app
          COPY . /app/
        DOCKER
        File.write("compose.toml", realized_node.subgraphs.map do |subgraph|
          name = subgraph.config_node.graphql_subgraph_name
          endpoint = "http://#{subgraph.name}:#{subgraph.exposed_port_no}/graphql"
          "[subgraphs.#{name}]\nintrospection_url = #{endpoint.inspect}\nurl = #{endpoint.inspect}\n"
        end.join("\n"))
        File.write("compose.sh", <<~'SHELL')
          #!/bin/sh
          set -eu
          grafbase compose --config /app/compose.toml > /schema/supergraph.graphql.tmp || {
            echo "Grafbase schema composition failed; inspect the subgraph SDL and the diagnostics above" >&2
            exit 1
          }
          test -s /schema/supergraph.graphql.tmp || {
            echo "Grafbase produced an empty supergraph schema" >&2
            exit 1
          }
          mv /schema/supergraph.graphql.tmp /schema/supergraph.graphql
        SHELL
        File.chmod(0o755, "compose.sh")
        collector = realized_node.collector
        telemetry = if collector
                      <<~TOML
                        [telemetry]
                        service_name = "#{realized_node.name}"

                        [telemetry.exporters.otlp]
                        enabled = true
                        endpoint = "#{collector.internal_url}"
                        protocol = "http"

                        [telemetry.tracing]
                        sampling = 1

                        [telemetry.tracing.propagation]
                        trace_context = true
                      TOML
                    else
                      ""
                    end
        File.write("gateway.toml", telemetry)
        realized_node.each_model_of_type(Mobilis::Model::File, &:write_file)
      end
    end
  end
end
