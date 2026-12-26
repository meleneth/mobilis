# frozen_string_literal: true

require "forwardable"

module Mobilis
  module Realized
    class Rails < Mobilis::Base::BuildForm
      Mobilis::Node::Rails.realized_class = self

      include Mobilis::PrettyPrint::PrettyPrintable
      include Forwardable
      attr_reader :primary_database, :env_db_url

      def_delegators :@config_node, :api_mode, :rails_new_command

      def initialize(env, config_node)
        super(env, config_node)

        @has_service_dir = true
        @has_data_volume = false
        use_project_root_build_context if local_gems.any?
      end

      def after_all_nodes_realized
        primary_database_config = config_node.primary_database
        return unless primary_database_config

        primary_database = @realized_env.realized_node_for_config_node(primary_database_config)
        unless primary_database.is_a?(Mobilis::Realized::PostgreSQL) || primary_database.is_a?(Mobilis::Realized::MySQL)
          raise Mobilis::NoSuchNode, "No realized primary database for #{name}"
        end

        @primary_database = primary_database
        register_depends_on(primary_database)
        envfile_name = primary_database.env_db_url.envfile_name
        raise Mobilis::NoSuchNode, "No database URL env var for #{name}" unless envfile_name

        @env_db_url = add_compose_aliased_var("DATABASE_URL",
                                              envfile_name,
                                              primary_database.env_db_url.value)
        add_compose_raw_var("RAILS_ENV", environment.to_s)
        add_compose_raw_var("RAILS_MIN_THREADS", 5)
        add_compose_raw_var("RAILS_MAX_THREADS", 5)
        register_external_port(exposed_port_no, "#{name}_WEB_PORT",
                               "#{name} web interface port")
      end

      def devcontainer_workspace
        "/rails"
      end

      def devcontainer_customizations
        {
          "vscode" => {
            "extensions" => [
              "Shopify.ruby-lsp"
            ],
            "settings" => {
              "rubyLsp.formatter" => "auto",
              "editor.formatOnSave" => true,
              "files.trimTrailingWhitespace" => true,
              "files.insertFinalNewline" => true
            }
          }
        }
      end

      def devcontainer_tmpfs
        ["/rails/tmp/pids"]
      end

      def kubernetes_target_port(port)
        # Thruster runs as an unprivileged user; preserve the Service URL.
        port == 80 ? 8080 : port
      end

      def configure_kubernetes_environment(values, root)
        master_key = File.join(root, name, "config", "master.key")
        values["RAILS_MASTER_KEY"] ||= File.read(master_key).strip if File.file?(master_key)
        values["RAILS_ENV"] = environment
        values["RAILS_LOG_TO_STDOUT"] = "true"
        values["RAILS_SERVE_STATIC_FILES"] = "true"
        values["THRUSTER_HTTP_PORT"] = "8080"
        collectors = connected_nodes(Mobilis::Realized::OtelCollector)
        raise ArgumentError, "Rails supports one OTEL Collector connection" if collectors.size > 1
        values["OTEL_EXPORTER_OTLP_ENDPOINT"] = collectors.first.internal_url if collectors.first
      end

      def exposed_port_no
        80
      end

      def required_plugins
        [
          Mobilis::Plugin::RailsBuilder,
          Mobilis::Plugin::RailsCreateModels,
          Mobilis::Plugin::RailsDBFanout,
          Mobilis::Plugin::RailsDBLibSupport,
          Mobilis::Plugin::RubyGems,
          Mobilis::Plugin::RailsTestMountSourceVolume
        ]
      end

      def service_writer
        Mobilis::ServiceWriter::Rails
      end

      def local_gems
        config_node.local_gems
      end

      def ppx_fields(dsl)
        dsl.instance_value "name", name
        dsl.instance_value "environment", environment
        dsl.instance_value "has_service_dir", has_service_dir
        dsl.instance_value "has_data_volume", has_data_volume
        # dsl.child_object "env_db_url", env_db_url
        dsl.child_object "primary_database", primary_database
        dsl.child_object "config_node", config_node
        #        extra_depends_on.each do |realized_node|
        #          dsl.child_object "Extra depends_on #{realized_node.name}", realized_node
        #        end
        dsl.env_vars all_emit_vars
      end

      private

      def use_project_root_build_context
        set_compose_build_context("./")
        compose[:build][:dockerfile] = "./#{name}/Dockerfile"
      end
    end
  end
end
