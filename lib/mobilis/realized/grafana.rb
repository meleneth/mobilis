# frozen_string_literal: true

module Mobilis
  module Realized
    class Grafana < Mobilis::Base::ImageForm
      Mobilis::Node::Grafana.realized_class = self

      ADMIN_USER = "admin"
      ADMIN_PASSWORD = "mobilis-admin"

      def initialize(realized_env, config_node)
        super(realized_env, config_node, ContainerVersions::GRAFANA)
        @has_service_dir = true
        @has_data_volume = true
        @has_dockerfile = false
        add_volume("./data/#{environment}/#{name}", "/var/lib/grafana")
        declare_storage("data", "/var/lib/grafana", fs_group: 472)
        add_volume("./#{name}/provisioning/datasources", "/etc/grafana/provisioning/datasources")
        add_volume("./#{name}/provisioning/dashboards", "/etc/grafana/provisioning/dashboards")
        add_compose_raw_var("GF_PATHS_PROVISIONING", "/etc/grafana/provisioning")
        add_compose_raw_var("GF_SECURITY_ADMIN_USER", ADMIN_USER)
        add_compose_raw_var("GF_SECURITY_ADMIN_PASSWORD", ADMIN_PASSWORD)
        register_external_port(exposed_port_no, "#{name}_WEB_PORT",
                               "#{name} web interface port")
        compose[:user] = "${HOST_UID}:${HOST_GID}"
      end

      def readme_section
        <<~MARKDOWN
          ## Grafana

          Grafana is generated with a non-default admin password so the demo does not force an initial password change.

          - Username: `#{ADMIN_USER}`
          - Password: `#{ADMIN_PASSWORD}`

          The password is for generated local/demo environments only. Change it before using the generated project for anything sensitive.
        MARKDOWN
      end

      def exposed_port_no
        3000
      end

      def after_all_nodes_realized
        realized_env.realized_nodes.each do |node|
          next unless [
            Mobilis::Realized::Loki,
            Mobilis::Realized::Prometheus,
            Mobilis::Realized::Jaeger
          ].any? { |klass| node.is_a?(klass) }

          register_depends_on(node)
        end
      end

      def dependant_services_require_restart?
        true
      end

      def service_writer
        Mobilis::ServiceWriter::Grafana
      end
    end
  end
end
