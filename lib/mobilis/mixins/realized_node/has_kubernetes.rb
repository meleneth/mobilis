# frozen_string_literal: true

module Mobilis
  module Mixins
    module RealizedNode
      module HasKubernetes
        def kubernetes_ports
          # @type var ports: Array[Integer]
          ports = []
          if respond_to?(:exposed_port_no)
            exposed = public_send(:exposed_port_no)
            ports << exposed if exposed.is_a?(Integer)
          end
          if respond_to?(:internal_port_no)
            internal = public_send(:internal_port_no)
            ports << internal if internal.is_a?(Integer)
          end
          ports.uniq
        end

        def kubernetes_port_name(port)
          "http-#{port}"
        end

        def kubernetes_target_port(port)
          port
        end

        def configure_kubernetes_environment(_values, _root)
        end

        def kubernetes_bindings
          compose_volumes.data.dup
        end

        def kubernetes_config_content(_universe, file)
          File.read(file)
        end

        def kubernetes_pod_spec
          {}
        end

        def kubernetes_resources(_universe)
          []
        end
      end
    end
  end
end
