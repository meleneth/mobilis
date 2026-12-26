# frozen_string_literal: true

module Mobilis
  module Realized
    class CppUDP < Mobilis::Base::BuildForm
      Mobilis::Node::CppUDP.realized_class = self

      def initialize(env, node)
        super
        @has_service_dir = true
        if node.port
          add_compose_raw_var("PORT", node.port)
          register_external_port(node.port, "#{name}_UDP_PORT", "#{name} UDP port", protocol: "udp") if node.publish_port
        end
        node.variables.each { |key, value| add_compose_raw_var(key, value) }
        set_healthcheck_command(node.health_command) if node.health_command
      end

      def exposed_port_no
        config_node.port
      end

      def internal_url
        super if exposed_port_no
      end

      def service_writer
        Mobilis::ServiceWriter::CppUDP
      end
    end
  end
end
