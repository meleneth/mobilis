# frozen_string_literal: true

require "gast"

module Mobilis
  module Plugin
    class RubyGems < Mobilis::Base::Plugin
      def hook_after_services_written
        @manifest.each_node_of_type(Mobilis::Realized::Rails) do |realized_env, realized_node|
          next unless realized_env.is_test?

          dependencies = gem_dependencies(realized_node)
          next if dependencies.empty?

          path = File.join(directory_service.project_dir(realized_node), "Gemfile")
          GAST.edit_file(path) do |gemfile|
            dependencies.each { |dependency| dependency.declare_in(gemfile) }
          end
          rails_builder.container_run_for(realized_node, "bundle install")
          commit_all "#{realized_node.name} declare Ruby dependencies"
        end
      end

      def rails_builder
        builder = @manifest.plugin_for Mobilis::Plugin::RailsBuilder
        raise "RailsBuilder plugin is required to add Ruby gems" unless builder.is_a?(Mobilis::Plugin::RailsBuilder)

        builder
      end

      def gem_dependencies(realized_node)
        ruby_gems = [] #: Array[Mobilis::Model::RubyGem]
        realized_node.config_node.models.each do |model|
          ruby_gems << model if model.is_a?(Mobilis::Model::RubyGem)
        end
        local_gems = realized_node.config_node.local_gems.map(&:gem_dependency)
        ruby_gems + local_gems
      end
    end
  end
end
