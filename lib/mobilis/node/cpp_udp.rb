# frozen_string_literal: true

module Mobilis
  module Node
    class CppUDP < Mobilis::Base::Node
      attr_reader :port, :publish_port, :executable, :project_files, :variables, :health_command

      def initialize(name, executable:, project_files:, port: nil, publish_port: false, variables: {}, health_command: nil, **args)
        super(name, **args)
        raise ArgumentError, "invalid service name" unless self.name.match?(/\A[a-z][a-z0-9-]*\z/)
        raise ArgumentError, "invalid executable" unless executable.is_a?(String) && executable.match?(/\A[A-Za-z][A-Za-z0-9_-]*\z/)
        raise ArgumentError, "invalid UDP port" unless port.nil? || (port.is_a?(Integer) && (1..65535).cover?(port))
        raise ArgumentError, "published UDP service requires port" if publish_port && port.nil?
        raise ArgumentError, "CMake project required" unless project_files.is_a?(Hash) && project_files.key?("CMakeLists.txt")
        project_files.each do |path, bytes|
          raise ArgumentError, "invalid project file" unless path.is_a?(String) && path.match?(/\A[A-Za-z0-9_-]+(?:[\/.][A-Za-z0-9_-]+)*\z/) && bytes.is_a?(String) && path != "Dockerfile"
        end
        raise ArgumentError, "invalid environment variables" unless variables.is_a?(Hash) && variables.all? { |key, value| key.is_a?(String) && key.match?(/\A[A-Z_][A-Z0-9_]*\z/) && key != "PORT" && value.is_a?(String) }
        raise ArgumentError, "invalid health command" unless health_command.nil? || (health_command.is_a?(String) && !health_command.strip.empty?)
        @internal_url_scheme = "udp"
        @executable, @port, @publish_port = executable, port, publish_port
        @project_files = project_files.transform_values { |bytes| bytes.dup.freeze }.freeze
        @variables = variables.transform_values { |value| value.dup.freeze }.freeze
        @health_command = health_command
      end

      def to_h
        super.merge(executable: executable, project_files: project_files, port: port,
                    publish_port: publish_port, variables: variables, health_command: health_command)
      end
    end
  end
end
