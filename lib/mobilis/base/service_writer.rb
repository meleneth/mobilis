require "yaml"
require "dast"

module Mobilis
  module Base
    class ServiceWriter
      include Mobilis::PrettyPrint::PrettyPrintable
      extend Forwardable

      attr_reader :manifest, :realized_env, :realized_node

      def self.generator_capabilities
        Mobilis::GeneratorCapabilities.browser
      end

      def_delegators :@manifest, :directory_service, :username, :commit_all

      def initialize(manifest, realized_env, realized_node)
        @manifest = manifest
        @realized_env = realized_env
        @realized_node = realized_node
      end

      # One owner for declared file overlays, after scaffolding and before
      # image builds. Both execution adapters enter this same lifecycle.
      def write
        models = realized_node.each_model_of_type(Mobilis::Model::File).to_a
        root = Dir.pwd
        duplicates = models.group_by { |model| File.expand_path(model.path, root) }
                           .select { |_path, entries| entries.size > 1 }
        unless duplicates.empty?
          raise ArgumentError, "Duplicate declared files for #{realized_node.name}: #{duplicates.keys.join(', ')}"
        end
        block_given? ? yield : write_scaffold
        Dir.chdir(root) do
          models.each(&:write_file)
          after_write
        end
      end

      def write_in_browser
        write
      end

      def write_scaffold
        raise "ServiceWriter must implement #write_scaffold"
      end

      def after_write
      end

      # Stamp Dockerfiles owned by this generator, never upstream images.
      def write_image_ownership
        return unless realized_node.compose_build_context

        original = DAST.parse_file("Dockerfile")
        project_name = realized_node.meta_project_name.to_s
        service_name = realized_node.name.to_s
        final_stage = original.stages.size - 1
        updated = original.edit do
          stage(final_stage) do
            label "org.opencontainers.image.vendor", "Mobilis"
            label "mobilis.project", project_name
            label "mobilis.service", service_name
          end
        end
        File.binwrite("Dockerfile", updated.to_source) unless original.to_source == updated.to_source
      end

      def ppx_fields(dsl)
        dsl.child_object "manifest", @manifest
        dsl.child_object "realized_env", @realized_env
        dsl.child_object "realized_node", @realized_node
      end
    end
  end
end
