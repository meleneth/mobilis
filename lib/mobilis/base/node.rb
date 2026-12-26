# frozen_string_literal: true

require "securerandom"

module Mobilis
  module Base
    class Node
      include Mobilis::RefSlot
      include Mobilis::Mixins::Node::HasModels
      include Mobilis::Mixins::Node::HasScripts
      include Mobilis::Mixins::Node::HasExtraDependsOn

      attr_reader :id, :name, :extra_depends_on
      attr_accessor :internal_url_scheme

      def initialize(name, id: nil, extra_depends_on: [], **refs)
        @name = name.tr("_", "-")

        @id = id || SecureRandom.uuid

        @extra_depends_on = extra_depends_on
        @internal_url_scheme = "http"

        # Store raw ref ids (like primary_database_id)
        refs.each do |k, v|
          instance_variable_set("@#{k}", v)
        end
      end

      # Registration belongs to the concrete realization, not the graph factory.
      class << self
        attr_writer :realized_class

        def realized_class
          return @realized_class if @realized_class

          parent = superclass
          parent.public_send(:realized_class) if parent.respond_to?(:realized_class)
        end
      end

      def realize(env)
        klass = self.class.realized_class
        raise "No RealizedNode for #{name}" unless klass

        klass.new(env, self)
      end

      def additional_service_names
        []
      end

      def validate_kubernetes!
      end

      def connect_from(consumer, force_skip_health_checks:, publish:, subscribe:)
        raise ArgumentError, "publish: and subscribe: require a messaging target" if publish || subscribe

        consumer.has_extra_depends_on(self, force_skip_health_checks: force_skip_health_checks)
      end

      def configure_connection_to(_provider)
      end

      def client_dependencies(_ecosystem)
        []
      end

      def connection_label(_dependency)
        nil
      end

      def browser_unsupported_reasons
        []
      end

      def run_command(command, commit_message)
        model = Mobilis::Model::RunCommand.new(command, commit_message)
        add_model(model)
        model
      end

      def env_var_alias(local_name, service_name)
        model = Mobilis::Model::EnvVarAlias.new(local_name, service_name)
        add_model(model)
        model
      end

      def embedded_archive(name, payload:, destination_prefix: nil)
        raise ArgumentError, "Embedded archive name cannot be empty" if name.to_s.strip.empty?

        archive = Mobilis::EmbeddedArchive.unpack(payload)
        paths = archive.entries.to_h do |entry|
          path = destination_prefix ? ::File.join(destination_prefix, entry.path) : entry.path
          [entry, path]
        end
        existing_paths = each_model_of_type(Mobilis::Model::File).map(&:path)
        conflict = paths.find { |_entry, path| existing_paths.include?(path) }
        raise ArgumentError, "Embedded archive member conflicts with existing file #{conflict.last}" if conflict

        paths.each do |entry, path|
          add_model(Mobilis::Model::File.new(path, entry.content, executable: entry.executable))
        end
        archive
      end

      def to_h
        # @type var h: Hash[Symbol, untyped]
        h = {
          id: id,
          name: name,
          type: self.class.name,
          extra_depends_on: extra_depends_on.map do |dep|
            target = dep[:target]
            dep.reject { |key, _| key == :target }.merge(name: target ? target.name : dep[:name])
          end,
          models: models.map(&:to_h)
        }
        h[:internal_url_scheme] = internal_url_scheme unless internal_url_scheme == "http"

        each_ref_id do |ref, id|
          key = self.class.ref_list_registry.any? { |slot| slot.name == ref } ? :"#{ref}_ids" : :"#{ref}_id"

          if key.to_s.end_with?("_ids")
            h[key] ||= []
            h[key] << id
          else
            h[key] = id
          end
        end

        h
      end
    end
  end
end
