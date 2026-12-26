# frozen_string_literal: true

module Mobilis
  module Realized
    class CppHTTP < HTTPApplication
      Mobilis::Node::CppHTTP.realized_class = self

      def initialize(env, node)
        super
        set_healthcheck_command("curl --fail --silent --max-time 4 http://127.0.0.1:#{exposed_port_no}/ready")
      end

      def after_all_nodes_realized
        super
        unsupported = [collector, cassandra, pubsub, kafka, *connected_nodes(Mobilis::Realized::Redis)].compact
        raise ArgumentError, "#{name}: C++ integration not implemented for #{unsupported.map(&:name).join(', ')}" unless unsupported.empty?
      end

      def service_writer
        Mobilis::ServiceWriter::CppHTTP
      end
    end
  end
end
