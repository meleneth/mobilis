require "dast"

module Mobilis
  module ServiceWriter
    class Rails < Mobilis::Base::ServiceWriter
      def self.generator_capabilities
        # The browser runs the real AppGenerator; config nodes declare which
        # host-dependent Rails features make a specific project incompatible.
        Mobilis::GeneratorCapabilities.browser
      end

      def write_scaffold
        Dir.chdir("..")
        rails_builder.container_run(realized_node.rails_new_command)
        Dir.chdir(@realized_node.name)
        FileUtils.rm_rf(".git")
        write_local_gems
        normalize_rails_runtime
        if realized_node.connected_nodes(Mobilis::Realized::Kafka).any?
          FileUtils.mkdir_p("lib")
          File.write("lib/mobilis_kafka.rb", File.read(File.expand_path("../templates/kafka/ruby.rb.template", File.dirname(File.expand_path(__FILE__)))))
        end
      end

      # Run the real Rails AppGenerator in CRuby/WASM rather than copying an
      # approximation of a Rails skeleton. The browser owns Git, so Rails
      # itself must not create a nested repository.
      def after_write
        @manifest.commit_all("add Rails project #{@realized_node.name}")
      end

      def write_in_browser
        write { write_browser }
      end

      def write_browser
        # Unlike the Rails CLI, Mobilis loads the generator directly inside
        # Ruby WASM. Initialize RubyGems before Rails evaluates Gem::Version.
        require "rubygems"
        require "mobilis/browser/wasi_ipaddr_compatibility"
        Mobilis::Browser::WasiIpAddrCompatibility.load!
        require "rails/generators/rails/app/app_generator"

        args = [realized_node.name]
        args << "--api" if realized_node.api_mode
        if realized_node.primary_database
          case realized_node.primary_database
          when Mobilis::Realized::PostgreSQL then args << "--database=postgresql"
          when Mobilis::Realized::MySQL then args << "--database=mysql"
          else raise ArgumentError, "Unsupported Rails database #{realized_node.primary_database.class}"
          end
        end
        # Rails' CI template shells out to git to discover the default branch.
        # Browser WASM has no host process execution, and the generated
        # project's Git history belongs to Mobilis, not Rails.
        args.concat(%w[--skip-bundle --skip-git --skip-ci])
        destination = File.expand_path("..", Dir.pwd)
        Mobilis::Browser::FileSystemCompatibility.without_posix_permissions do
          # Rails is loaded dynamically and does not provide RBS for its generator API.
          # Keep this runtime-only integration at the framework boundary.
          generator = Object.const_get("Rails::Generators::AppGenerator")
          generator.public_send(:start, args, destination_root: destination)
        end
        raise "Rails generator did not write config/application.rb" unless File.file?("config/application.rb")
        raise "Rails generator did not write Gemfile" unless File.file?("Gemfile")

        normalize_rails_runtime
      end

      def rails_builder
        builder = @manifest.plugin_for Mobilis::Plugin::RailsBuilder
        raise "RailsBuilder plugin is required to generate Rails services" unless builder.is_a?(Mobilis::Plugin::RailsBuilder)

        builder
      end

      def normalize_rails_runtime
        version = ruby_version
        image = ruby_image
        has_local_gems = local_gems?
        service_name = has_local_gems ? realized_node.name : ""
        gem_paths = [] #: Array[String]
        gem_paths = realized_node.local_gems.map(&:root_path).uniq if has_local_gems

        File.write(".ruby-version", "ruby-#{version}\n")

        Mobilis::FileLines.edit("Gemfile") do
          replace_line(/^ruby\s+["']/) { %(ruby "#{version}") }
        end

        original = DAST.parse_file("Dockerfile")
        updated = normalize_dockerfile(original, version, image, service_name, gem_paths)
        File.binwrite("Dockerfile", updated.to_source) unless updated.to_source == original.to_source

        write_root_context_dockerignore(service_name) if has_local_gems

        File.binwrite("bin/docker-entrypoint", <<~BASH)
          #!/bin/bash -e

          # If running the rails server then create or migrate existing database.
          # Docker DNS and healthcheck state can lag briefly on Windows, so retry startup preparation.
          if [ "${@: -2:1}" == "./bin/rails" ] && [ "${@: -1:1}" == "server" ]; then
            for attempt in 1 2 3 4 5; do
              ./bin/rails db:prepare && break
              status=$?
              if [ "$attempt" = "5" ]; then
                exit "$status"
              fi
              sleep 2
            done
          fi

          exec "${@}"
        BASH
      end

      def normalize_dockerfile(document, version, image, service_name, gem_paths)
        global_args = document.instructions.take_while { |node| !node.is_a?(DAST::From) }.select { |node| node.is_a?(DAST::Arg) }
        has_ruby_arg = global_args.any? do |node|
          entries = DAST::Declarations.entries(node) || raise(ArgumentError, "unsupported global ARG")
          entries.any? { |entry| entry.first == "RUBY_VERSION" }
        end
        base_image = document.stage("base").from.image || raise(ArgumentError, "unsupported Rails base FROM")
        replace_base = base_image.source.match?(%r{\A(?:registry\.docker\.com/|docker\.io/)?library/ruby:\$RUBY_VERSION-slim\z}i)
        dependency_match = ->(copy) { copy.sources == %w[Gemfile Gemfile.lock] && copy.destination == "./" && copy.flags == {} }
        build_candidates = document.stages.select do |stage|
          stage.instructions_of(DAST::Copy).any?(&dependency_match)
        end
        build_index = DAST.exactly_one(build_candidates, "Rails dependency COPY stage").index
        runtime_index = document.stages.last.index
        document.edit do
          arg "RUBY_VERSION", version if has_ruby_arg
          stage("base").base_image(image) if replace_base
          stage(build_index) do
            insert_before(select_copy(&dependency_match)) do
              append_run 'mkdir -p "${BUNDLE_PATH}" && chmod -R 777 "${BUNDLE_PATH}"'
              gem_paths.each { |path| append_copy path, "/#{path}" }
            end
            unless gem_paths.empty?
              replace_copy select_copy(&dependency_match), "#{service_name}/Gemfile", "#{service_name}/Gemfile.lock", "./"
              vendor = copies.select { |copy| copy.sources == ["vendor/*"] && copy.destination == "./vendor/" && copy.flags == {} }
              unless vendor.empty?
                replace_copy DAST.exactly_one(vendor, "Rails vendor COPY"), "#{service_name}/vendor/*", "./vendor/"
              end
              application = select_copy { |copy| copy.sources == ["."] && copy.destination == "." && copy.flags == {} }
              replace_copy application, "#{service_name}/", "."
            end
          end
          unless gem_paths.empty?
            stage(runtime_index) do
              application = select_copy { |copy| copy.sources == ["/rails"] && copy.destination == "/rails" && copy.flags && copy.flags["from"] == "build" }
              insert_before(application) do
                gem_paths.each { |path| append_copy "/#{path}", "/#{path}", from: "build" }
              end
            end
          end
        end
      end
      private :normalize_dockerfile

      def ruby_image
        Mobilis::ContainerVersions::RUBY
      end

      def ruby_version
        ruby_image.split(":", 2).fetch(1).split("-", 2).first
      end

      def write_local_gems
        return unless local_gems?

        Dir.chdir("..") do
          realized_node.local_gems.each(&:write_files)
        end
      end

      def write_root_context_dockerignore(service_name)
        lines = ["**", "!#{service_name}/", "!#{service_name}/**"]
        realized_node.local_gems.each do |gem|
          parts = gem.root_path.split("/")
          parts.length.times { |index| lines << "!#{parts.first(index + 1).join("/")}/" }
          lines << "!#{gem.root_path}/**"
        end
        File.write("Dockerfile.dockerignore", "#{lines.uniq.join("\n")}\n")
      end

      def local_gems?
        node = @realized_node
        return false unless node.is_a?(Mobilis::Realized::Rails)

        node.local_gems.any?
      end

      def write_compose_file
        service_details = {} #: Hash[Symbol, untyped]
        service_details[:image] = "#{username}/#{@realized_node.name}"
        service_details[:build] = { context: "./#{realized_node.name}" }
        service_details[:environment] = @realized_node.env_vars_for_compose_environment.map(&:compose_repr)
        service = {} #: Hash[String, Hash[Symbol, untyped]]
        service[@realized_node.name] = service_details
        services = { services: service }

        directory_service.chdir_compose
        File.write("#{realized_node.name}.yml", ::YAML.dump(Mobilis::YAML.deep_stringify_keys(services)))
        commit_all("Compose for #{realized_node.name}")

        #---
        # services:
        #  user-service:
        #    image: meleneth/user-service
        #    ports:
        #    - "${USER_SERVICE_EXTERNAL_PORT_NO}:${USER_SERVICE_INTERNAL_PORT_NO}"
        #    environment:
        #    - RAILS_ENV=production
        #    - RAILS_MASTER_KEY=1964398f8e61c3992e058751dc5e257c
        #    - RAILS_MIN_THREADS=5
        #    - RAILS_MAX_THREADS=5
        #    - DATABASE_URL=${USER_SERVICE_DATABASE_URL}
        #    build:
        #      context: "./user-service"
        #    links:
        #    - userdb
        #    depends_on:
        #    - userdb
      end
    end
  end
end
