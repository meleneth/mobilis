# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"

module Mobilis
  module Kubernetes
    # Adapts the realized graph and its generated files; Compose remains untouched.
    class Generator
      REGISTRY = "registry.deva.station"

      attr_reader :manifest, :root

      def initialize(manifest, root)
        @manifest = manifest
        @root = File.expand_path(root)
      end

      def write
        universes = manifest.kubernetes_universes
        universes.each do |universe|
          directory = File.join(root, "kubernetes", universe.environment)
          FileUtils.mkdir_p(directory)
          resources = resources_for(universe)
          File.write(File.join(directory, "resources.yml"), resources.map { |resource| ::YAML.dump(resource) }.join)
          File.write(File.join(directory, "builds.json"), JSON.pretty_generate(builds_for(universe)) + "\n")
          File.write(File.join(directory, "universe.json"), JSON.pretty_generate(
            project: universe.project, environment: universe.environment, namespace: universe.namespace,
            domain: universe.domain, public: universe.public_services
          ) + "\n")
        end
        File.write(File.join(root, "deploy-kubernetes"), deployment_helper)
        FileUtils.chmod("+x", File.join(root, "deploy-kubernetes"))
      end

      def builds_for(universe)
        universe.services.filter_map do |node|
          build = node.compose.clean_shrunk[:build]
          next unless build
          raise ArgumentError, "Kubernetes build must be a mapping for #{node.name}" unless build.is_a?(Hash)

          unsupported = build.keys - %i[context dockerfile args target labels]
          raise ArgumentError, "Unsupported Kubernetes build options for #{node.name}: #{unsupported}" unless unsupported.empty?
          build_labels = build.fetch(:labels) { Hash.new }
          raise ArgumentError, "Kubernetes build labels must be a mapping for #{node.name}" unless build_labels.is_a?(Hash)
          labels = build_labels.merge(
            "org.opencontainers.image.vendor" => "Mobilis", "mobilis.project" => universe.project,
            "mobilis.environment" => universe.environment, "mobilis.service" => node.name
          )
          {service: node.name, image: image_for(universe, node), build: build.merge(labels: labels)}
        end
      end

      def image_for(universe, node)
        return node.compose_image unless node.compose_build_context

        # Devastation configures this registry and its CA for Docker and Kind.
        "#{REGISTRY}/#{universe.project}/#{node.name}:#{universe.environment}"
      end

      def resources_for(universe)
        resources = [resource(universe, "v1", "Namespace", universe.namespace,
          nil, namespaced: false)]
        resources.first["metadata"]["labels"]["istio-injection"] = "enabled"
        universe.services.each do |node|
          configs, volumes, mounts = configuration_for(universe, node)
          resources.concat(configs)
          resources.concat(node.kubernetes_resources(universe) do |api, kind, name, spec, service:|
            resource(universe, api, kind, name, spec, service: service)
          end)
          ports = ports_for(node)
          unless ports.empty?
            resources << resource(universe, "v1", "Service", node.name,
              {"type" => "ClusterIP", "selector" => universe.labels(node.name),
               "ports" => ports.map { |port| {"name" => port_name(node, port), "port" => port, "targetPort" => target_port_for(node, port)} }}, service: node.name)
          end
          # @type var container: Hash[String, Mobilis::data_value]
          container = {"name" => node.name, "image" => image_for(universe, node),
                       "imagePullPolicy" => node.compose_build_context ? "Always" : "IfNotPresent",
                       "env" => environment_for(node), "volumeMounts" => mounts,
                       "ports" => ports.map { |port| {"name" => port_name(node, port), "containerPort" => target_port_for(node, port)} }}
          compose = node.compose.clean_shrunk
          command = compose[:command]
          entrypoint = compose[:entrypoint]
          container["args"] = command if command.is_a?(String) || command.is_a?(Array)
          container["command"] = entrypoint if entrypoint.is_a?(String) || entrypoint.is_a?(Array)
          container["readinessProbe"] = {"tcpSocket" => {"port" => target_port_for(node, ports.first)}, "initialDelaySeconds" => 5, "periodSeconds" => 30} unless ports.empty?
          # @type var pod_spec: Hash[String, Mobilis::data_value]
          pod_spec = {"containers" => [container], "volumes" => volumes}
          groups = node.storage_requirements.filter_map { |storage| storage[:fs_group] }.uniq
          raise ArgumentError, "Conflicting storage groups for #{node.name}" if groups.size > 1
          pod_spec["securityContext"] = {"fsGroup" => groups.first} unless groups.empty?
          pod_spec.merge!(node.kubernetes_pod_spec)
          template = {"metadata" => {"labels" => universe.labels(node.name),
                                     "annotations" => {"readiness.status.sidecar.istio.io/periodSeconds" => "30", "mobilis.io/config-digest" => Digest::SHA256.hexdigest(JSON.generate(configs))}},
                      "spec" => pod_spec}
          resources << resource(universe, "apps/v1", "Deployment", node.name,
            {"replicas" => 1, "strategy" => {"type" => "Recreate"},
             "selector" => {"matchLabels" => universe.labels(node.name)}, "template" => template}, service: node.name)
        end
        resources.concat(istio_resources(universe))
        identities = resources.map { |object| [object["kind"], object.dig("metadata", "namespace"), object.dig("metadata", "name")] }
        raise ArgumentError, "Kubernetes resource identity collision" unless identities.uniq.size == identities.size
        resources
      end

      private

      def resource(universe, api, kind, name, spec, service: nil, namespaced: true)
        metadata = {"name" => name, "labels" => universe.labels(service)}
        metadata["namespace"] = universe.namespace if namespaced
        result = {"apiVersion" => api, "kind" => kind, "metadata" => metadata}
        result["spec"] = spec if spec
        result
      end

      def ports_for(node)
        node.kubernetes_ports
      end

      def port_name(node, port)
        node.kubernetes_port_name(port)
      end

      def target_port_for(node, port)
        node.kubernetes_target_port(port)
      end

      def environment_for(node)
        values = node.compose_environment_override.vars_for_compose.to_h do |var|
          value = var.value
          if var.is_alias_only
            source = node.realized_env.all_envfile_vars.find { |candidate| candidate.envfile_name == var.envfile_name && !candidate.is_alias_only }
            raise ArgumentError, "Unresolved environment alias: #{var.envfile_name}" unless source
            value = source.value
          end
          [var.key.to_s, value.to_s]
        end
        node.configure_kubernetes_environment(values, root)
        values.sort.map do |name, value|
          {"name" => name.to_s, "value" => value.nil? ? "" : value.to_s}
        end
      end

      def configuration_for(universe, node)
        # @type var data: Hash[String, String]
        data = {}
        # @type var volumes: Array[Hash[String, untyped]]
        volumes = []
        # @type var mounts: Array[Hash[String, untyped]]
        mounts = []
        # @type var configs: Array[Hash[String, untyped]]
        configs = []
        node.storage_requirements.each do |storage|
          volume_name = "state-#{storage.fetch(:name)}"
          if universe.persistent_storage?
            claim_name = "#{universe.namespace}-#{node.name}-#{storage.fetch(:name)}"
            configs << resource(universe, "v1", "PersistentVolumeClaim", claim_name,
              {"accessModes" => ["ReadWriteOnce"], "resources" => {"requests" => {"storage" => storage.fetch(:size)}}}, service: node.name)
            volumes << {"name" => volume_name, "persistentVolumeClaim" => {"claimName" => claim_name}}
          else
            volumes << {"name" => volume_name, "emptyDir" => Hash.new}
          end
          mounts << {"name" => volume_name, "mountPath" => storage.fetch(:path)}
        end
        # Declared state replaces Compose data binds. Configuration stays embedded.
        bindings = node.kubernetes_bindings
        bindings.each_with_index do |(source, destination), index|
          destination = destination.delete_suffix(":ro")
          next if node.storage_requirements.any? { |storage| storage[:path] == destination }
          volume_name = "v#{index}"
          source_var = source.match(/\A\$\{([^}]+)\}\z/)
          if source_var
            var = node.realized_env.all_envfile_vars.find { |candidate| candidate.envfile_name == source_var[1] }
            raise ArgumentError, "Unknown volume variable: #{source}" unless var
            source = var.value.to_s
          end
          if source.start_with?("./data/")
            raise ArgumentError, "Undeclared Kubernetes state path for #{node.name}: #{destination}"
          end
          # Application source is already baked into its normal Mobilis build.
          next if node.compose_build_context && source == "./#{node.name}"
          path = File.expand_path(source, root)
          unless path.start_with?(root + "/") && File.exist?(path)
            raise ArgumentError, "Unsupported or missing Kubernetes configuration mount for #{node.name}: #{source}"
          end
          files = File.directory?(path) ? Dir.glob(File.join(path, "**", "*")).select { |file| File.file?(file) }.sort : [path]
          if files.empty?
            volumes << {"name" => volume_name, "emptyDir" => {}}
            mounts << {"name" => volume_name, "mountPath" => destination, "readOnly" => true}
            next
          end
          items = files.map.with_index do |file, file_index|
            key = "v#{index}-#{file_index}"
            content = node.kubernetes_config_content(universe, file)
            data[key] = content
            {"key" => key, "path" => File.directory?(path) ? file.delete_prefix(path + "/") : File.basename(file)}
          end
          volumes << {"name" => volume_name, "configMap" => {"name" => node.name, "items" => items}}
          mount = {"name" => volume_name, "mountPath" => destination, "readOnly" => true}
          mount["subPath"] = File.basename(path) unless File.directory?(path)
          mounts << mount
        end
        unless data.empty?
          raise ArgumentError, "ConfigMap for #{node.name} exceeds 1 MiB" if data.values.sum(&:bytesize) > 1_000_000
          config = resource(universe, "v1", "ConfigMap", node.name, nil, service: node.name)
          config["data"] = data
          configs << config
        end
        [configs, volumes, mounts]
      end

      def istio_resources(universe)
        return [] if universe.public_services.empty?
        gateway = resource(universe, "networking.istio.io/v1", "Gateway", "mobilis", {
          "selector" => {"istio" => "ingressgateway"},
          "servers" => [{"port" => {"number" => 80, "name" => "http", "protocol" => "HTTP"},
                         "hosts" => universe.public_services.values.sort}]
        })
        routes = universe.public_services.sort.map do |name, host|
          node = universe.services.find { |service| service.name == name }
          raise ArgumentError, "No realized service for exposed host #{name}" unless node

          resource(universe, "networking.istio.io/v1", "VirtualService", name, {
            "hosts" => [host], "gateways" => ["mobilis"],
            "http" => [{"route" => [{"destination" => {"host" => "#{name}.#{universe.namespace}.svc.cluster.local",
                                                       "port" => {"number" => node.exposed_port_no}}}]}]
          }, service: name)
        end
        [gateway, *routes]
      end

      def deployment_helper
        File.read(File.join(File.dirname(File.expand_path(__FILE__)), "deploy.rb"))
      end
    end
  end
end
