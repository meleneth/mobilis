# frozen_string_literal: true

module Mobilis
  module Realized
    # Shared realization of the two HTTP application archetypes.
    class HTTPApplication < Mobilis::Base::BuildForm
      def database = @http_connections[:database]
      def collector = @http_connections[:collector]
      def cassandra = @http_connections[:cassandra]
      def pubsub = @http_connections[:pubsub]
      def kafka = @http_connections[:kafka]

      def initialize(env, node)
        super
        # @type ivar @http_connections: Hash[Symbol, untyped]
        @http_connections = {}
        @has_service_dir = true
        register_external_port(exposed_port_no, "#{name}_WEB_PORT", "#{name} HTTP port") if config_node.publish_port
        add_compose_raw_var("PORT", exposed_port_no)
      end

      def exposed_port_no
        config_node.port
      end

      def after_all_nodes_realized
        connected_nodes(Mobilis::Base::RealizedNode).each do |provider|
          provider.configure_http_application(self)
        end
      end

      def register_http_connection(role, provider, description:)
        if @http_connections.key?(role)
          raise ArgumentError, "#{name} supports one #{description}"
        end
        @http_connections[role] = provider
      end

      def otel_enabled?
        !collector.nil?
      end
    end
  end
end
