# frozen_string_literal: true

require "dast"

module Mobilis
  module Plugin
    class RailsBuilder < Mobilis::Base::Plugin
      def create_builder_images
        directory_service.mkdir_rails_builder
        directory_service.chdir_rails_builder
        create_rails_builder_dockerfile
        @manifest.commit_all("Add rails builder Dockerfile")
        build_rails_builder
        directory_service.chdir_generate
      end

      def create_browser_builder_images
        directory_service.mkdir_rails_builder
        directory_service.chdir_rails_builder
        create_rails_builder_dockerfile
        directory_service.chdir_generate
        manifest.commit_all("Add rails builder Dockerfile")
      end

      def rails_builder_image
        "#{username}/rails-builder"
      end

      def oblivious_run_command(command)
        puts "-> Running --> #{command}"
        return if system(command)

        status = $?
        raise("Command failed (#{status&.exitstatus || 1}): #{command}")
      end

      def run_docker(cmd)
        oblivious_run_command "docker #{cmd}"
      end

      def build_rails_builder
        run_docker "build -t #{rails_builder_image} --build-arg USER_ID=#{host_user_id} --build-arg GROUP_ID=#{host_group_id} ."
      end

      def container_run(command, workdir: nil)
        container_workdir = ["/usr/src/app", workdir].compact.join("/")
        run_docker "run --rm -v #{getwd}:/usr/src/app -w #{container_workdir} #{rails_builder_image} #{command}"
      end

      def container_run_for(realized_node, command)
        project_dir = directory_service.project_dir(realized_node)
        Dir.chdir(File.dirname(project_dir)) do
          container_run(command, workdir: realized_node.name)
        end
      end

      def getwd
        Dir.pwd
      end

      def host_user_id
        return 1000 if Gem.win_platform?
        return 1000 if Process.uid.zero?

        Process.uid
      end

      def host_group_id
        return 1000 if Gem.win_platform?
        return 1000 if Process.gid.zero?

        Process.gid
      end

      def set_file_contents(filename, contents)
        File.open(filename, "w") do |f|
          f.write contents
        end
      end

      def create_rails_builder_dockerfile
        bundler_version = Mobilis::ContainerVersions::BUNDLER
        document = DAST.build do
          from Mobilis::ContainerVersions::RUBY do
            append_run "apt-get update -qq && apt-get install -y nodejs postgresql-client"
            append_run do
              command "apt-get update -qq"
              command "DEBIAN_FRONTEND=noninteractive apt-get install -yq --no-install-recommends build-essential gnupg2 curl less git nodejs postgresql-client"
              command "apt-get clean"
              command "rm -rf /var/cache/apt/archives/*"
              command "rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*"
              command "truncate -s 0 /var/log/*log"
            end

            append_run "gem update --system"
            gem_install "bundler", version: bundler_version, documentation: true
            gem_install(*%w[rails pg mysql2 minitest rspec-rails puma jbuilder sqlite3 redis kredis bcrypt image_processing graphql], documentation: true)

            env "BUNDLE_PATH", "/tmp/bundle"
            env "BUNDLE_USER_HOME", "/tmp/bundle"
            env "BUNDLE_APP_CONFIG", "/tmp/bundle/config"
            env "PATH", '/tmp/bundle/bin:$PATH'

            arg "USER_ID"
            arg "GROUP_ID"
            append_run 'addgroup --gid $GROUP_ID rubyuser'
            append_run "adduser --disabled-password --gecos '' --uid $USER_ID --gid $GROUP_ID rubyuser"
            append_run "mkdir -p /tmp/bundle && chown -R rubyuser:rubyuser /tmp/bundle"
            append_run "mkdir -p /app && chown -R rubyuser:rubyuser /app"
            workdir "/app"
            user "rubyuser"
            append_run "bundle config set --global path /tmp/bundle"
            append_run "bundle config set --global bin /tmp/bundle/bin"
          end
        end
        File.binwrite("Dockerfile", document.to_source)
      end
    end
  end
end
