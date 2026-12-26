# frozen_string_literal: true

module Mobilis
  module Realized
    class Alloy < Mobilis::Base::ImageForm
      Mobilis::Node::Alloy.realized_class = self

      attr_reader :loki

      def initialize(realized_env, config_node)
        super(realized_env, config_node, Mobilis::ContainerVersions::ALLOY)
        @has_service_dir = true
        declare_storage("data", "/var/lib/alloy/data", fs_group: 473)
        add_volume("./#{name}/config.alloy", "/etc/alloy/config.alloy")
        add_volume("/var/run/docker.sock", "/var/run/docker.sock:ro")
        compose[:command] << "run"
        compose[:command] << "/etc/alloy/config.alloy"
        compose[:command] << "--server.http.listen-addr=0.0.0.0:12345"
        compose[:command] << "--storage.path=/var/lib/alloy/data"
      end

      def after_all_nodes_realized
        loki_config = config_node.loki
        @loki = realized_env.realized_node_for_config_node(loki_config) if loki_config
        @loki ||= realized_env.find_realized_node_by_name("loki")
        loki = @loki
        register_depends_on(loki) if loki
      end

      def kubernetes_bindings
        super.reject { |source, _destination| source == "/var/run/docker.sock" }
      end

      def kubernetes_pod_spec
        {"serviceAccountName" => name}
      end

      def kubernetes_config_content(universe, _file)
        raise ArgumentError, "Alloy requires a connected Loki service" unless loki
        <<~ALLOY
          discovery.kubernetes "pods" {
            role = "pod"
            namespaces { names = ["#{universe.namespace}"] }
            selectors {
              role = "pod"
              label = "app.kubernetes.io/managed-by=mobilis"
            }
          }
          discovery.relabel "pods" {
            targets = discovery.kubernetes.pods.targets
            rule {
              source_labels = ["__meta_kubernetes_pod_label_mobilis_io_service"]
              target_label = "service"
            }
            rule {
              source_labels = ["__meta_kubernetes_pod_label_mobilis_io_service"]
              target_label = "service_name"
            }
            rule {
              source_labels = ["__meta_kubernetes_namespace"]
              target_label = "namespace"
            }
            rule {
              source_labels = ["__meta_kubernetes_pod_container_name"]
              target_label = "container"
            }
          }
          loki.source.kubernetes "pods" {
            targets = discovery.relabel.pods.output
            forward_to = [loki.write.default.receiver]
          }
          loki.write "default" {
            endpoint { url = "http://#{loki.name}:3100/loki/api/v1/push" }
          }
        ALLOY
      end

      def kubernetes_resources(universe)
        account = yield("v1", "ServiceAccount", name, nil, service: name)
        role = yield("rbac.authorization.k8s.io/v1", "Role", name, nil, service: name)
        role["rules"] = [{"apiGroups" => [""], "resources" => ["pods", "pods/log"], "verbs" => ["get", "list", "watch"]}]
        binding = yield("rbac.authorization.k8s.io/v1", "RoleBinding", name, nil, service: name)
        binding["subjects"] = [{"kind" => "ServiceAccount", "name" => name, "namespace" => universe.namespace}]
        binding["roleRef"] = {"apiGroup" => "rbac.authorization.k8s.io", "kind" => "Role", "name" => name}
        [account, role, binding]
      end

      def exposed_port_no
        12345
      end

      def service_writer
        Mobilis::ServiceWriter::Alloy
      end
    end
  end
end
