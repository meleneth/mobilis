module Mobilis
  module Primitives
    class PortMap
      attr_reader :internal_port_no, :external_port_no, :memo, :protocol

      include Mobilis::PrettyPrint::PrettyPrintable

      def initialize(external_port_no, internal_port_no, memo = "Unknown port mapping", protocol: "tcp")
        @external_port_no = external_port_no
        @internal_port_no = internal_port_no
        raise ArgumentError, "invalid port protocol" unless %w[tcp udp].include?(protocol)
        @protocol = protocol
        @memo = memo
      end

      def as_key
        "#{external_port_no}:#{value}"
      end

      def key
        protocol == "tcp" ? external_port_no : "#{external_port_no}/udp"
      end

      def value
        protocol == "tcp" ? internal_port_no : "#{internal_port_no}/udp"
      end

      def to_compose
        as_key
      end

      def name
        as_key
      end

      def ppx_fields(dsl)
        dsl.instance_value "external", external_port_no
        dsl.instance_value "internal", internal_port_no
        dsl.instance_value "memo", memo
      end
    end
  end
end
