# frozen_string_literal: true

module Mobilis
  module Model
    class RubyGem
      def requires_host_execution?
        true
      end

      attr_reader :name, :git, :branch, :group, :path, :require_name, :version

      def initialize(name, git: nil, branch: nil, group: nil, path: nil, require_name: nil, version: nil)
        @name = name
        @git = git
        @branch = branch
        @group = group
        @path = path
        @require_name = require_name
        @version = version
      end

      # Translate the model's dependency intent, not source text or CLI flags.
      def declare_in(gemfile)
        groups = group&.split(",")&.map { |value| value.strip.to_sym }
        options = {git: git, branch: branch, path: path, require: require_name,
                   group: groups}.compact
        requirements = version&.split(",")&.map(&:strip)
        gemfile.gem(name, requirements: requirements, **options)
      end

      def to_h
        {
          type: self.class.name,
          name: name,
          git: git,
          branch: branch,
          group: group,
          path: path,
          require_name: require_name,
          version: version
        }.compact
      end

      def self.from_h(hash)
        new(
          hash[:name],
          git: hash[:git],
          branch: hash[:branch],
          group: hash[:group],
          path: hash[:path],
          require_name: hash[:require_name],
          version: hash[:version]
        )
      end
    end
  end
end
