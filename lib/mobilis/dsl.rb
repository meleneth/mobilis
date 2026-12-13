# frozen_string_literal: true

module Mobilis
  module DSL
    def self.build(name, starting_port: 11_000, &block)
      system = Mobilis::System.new(name, starting_port: starting_port)
      ctx = DSLContext.new(system)
      ctx.instance_exec(&block)
      system
    end

    def self.generate(name, starting_port: 11_000, &block)
      system = build(name, starting_port: starting_port, &block)
      Manifest.new(system).materialize
    end

    class DSLContext
      attr_reader :system

      def initialize(system)
        @system = system
        # @type ivar @named: Hash[String, Mobilis::Base::Node]
        @named = {}
      end

      def deploy_kubernetes(domain, &block)
        raise ArgumentError, "Only one deploy_kubernetes declaration is allowed" if system.kubernetes_deployment

        declaration = Mobilis::Kubernetes::Declaration.new(domain)
        declaration.instance_exec(&block) if block
        system.kubernetes_deployment = declaration
      end

      def rails(name, primary_database: nil, api: false, &block)
        node = Mobilis::Node::Rails.new(name)
        node.primary_database = primary_database
        node.api_mode = api
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def rack(name, instances: 1, &block)
        node = Mobilis::Node::Rack.new(name, instances: instances)
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def postgres(name, &block)
        node = Mobilis::Node::PostgreSQL.new(name)
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def airflow(name, &block)
        node = Mobilis::Node::Airflow.new(name)
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def cassandra(name, &block)
        node = Mobilis::Node::Cassandra.new(name)
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def pgadmin(name, databases: [], &block)
        node = Mobilis::Node::Pgadmin.new(name)
        Array(databases).each { |database| node.add_database(database) }
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def mysql(name, &block)
        node = Mobilis::Node::MySQL.new(name)
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def redis(name, &block)
        node = Mobilis::Node::Redis.new(name)
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def s3(name, buckets: [], &block)
        node = Mobilis::Node::S3Storage.new(name)
        Array(buckets).each { |bucket| node.bucket(bucket) }
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def s3_storage(name, buckets: [], &block)
        if block
          s3(name, buckets: buckets, &block)
        else
          s3(name, buckets: buckets)
        end
      end

      def otel_collector(name, &block)
        node = Mobilis::Node::OtelCollector.new(name)
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def flask(name, &block)
        node = Mobilis::Node::Flask.new(name)
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def grafana(name, &block)
        node = Mobilis::Node::Grafana.new(name)
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def loki(name, &block)
        node = Mobilis::Node::Loki.new(name)
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def alloy(name, loki: nil, &block)
        node = Mobilis::Node::Alloy.new(name)
        node.loki = loki
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def jaeger(name, &block)
        node = Mobilis::Node::Jaeger.new(name)
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def localstack(name, &block)
        node = Mobilis::Node::Localstack.new(name)
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def prometheus(name, &block)
        node = Mobilis::Node::Prometheus.new(name)
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def goaws(name, &block)
        node = Mobilis::Node::GoAws.new(name)
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def google_pubsub(name, project: "mobilis-local", publish_port: false, &block)
        node = Mobilis::Node::GooglePubSub.new(name, project_id: project, publish_port: publish_port)
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def kafka(name, publish_port: false, brokers: 1, &block)
        node = Mobilis::Node::Kafka.new(name, publish_port: publish_port, brokers: brokers)
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def fastapi(name, port: 8000, publish_port: true, &block)
        add_http_service(Mobilis::Node::FastAPI, name, port, publish_port: publish_port, &block)
      end

      def go_http(name, port: 8080, publish_port: true, &block)
        add_http_service(Mobilis::Node::GoHTTP, name, port, publish_port: publish_port, &block)
      end

      def cpp_udp(name, **options, &block)
        node = Mobilis::Node::CppUDP.new(name, **options)
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      def cpp_http(name, port: 12333, publish_port: true, &block)
        add_http_service(Mobilis::Node::CppHTTP, name, port, publish_port: publish_port, &block)
      end

      def envoy(name, port: 8080, verification_port: nil, &block)
        add_http_service(Mobilis::Node::Envoy, name, port, verification_port: verification_port, &block)
      end

      def grafbase(name, port: nil, &block)
        node = Mobilis::Node::Grafbase.new(name, port: port)
        system << node
        @named[name] = node
        block&.call(node)
        node
      end

      # One default HTTP route. Both values are independent percentages.
      def route(from:, to:, candidate: nil, shadow: nil, mirror_percent: 0, candidate_percent: 0)
        [mirror_percent, candidate_percent].each do |percent|
          unless percent.is_a?(Integer) && (0..100).cover?(percent)
            raise ArgumentError, "Routing percentages must be integers from 0 to 100"
          end
        end
        if !candidate && (shadow || mirror_percent != 0 || candidate_percent != 0)
          raise ArgumentError, "A candidate is required for mirroring or splitting"
        end
        source = from.is_a?(String) ? named(from) : from
        targets = [to, candidate, shadow].compact.map { |target| target.is_a?(String) ? named(target) : target }
        raise ArgumentError, "Route backends must be distinct" if targets.uniq.length != targets.length
        raise ArgumentError, "Only one default route is supported" if source.extra_depends_on.any? { |dep| dep[:http_route] }

        targets.each_with_index do |target, index|
          edge = source.has_extra_depends_on(target)
          # @type var settings: Mobilis::http_route_settings
          settings = {
            weight: if index.zero?
                      100 - candidate_percent
                    else
                      ((index == 1) ? candidate_percent : 0)
                    end,
            mirror_percent: if index == (shadow ? 2 : 1)
                              mirror_percent
                            else
                              0
                            end
          }
          settings[:mirror_only] = true if index == 2
          edge[:http_route] = settings
        end
        source
      end

      def add_http_service(klass, name, port, **options, &block)
        node = klass.new(name, port: port, **options)
        system << node
        @named[name] = node
        block&.call(node)
        node
      end
      private :add_http_service

      def connect(from:, to:, force_skip_health_checks: false, publish: nil, subscribe: nil)
        from_node = from.is_a?(String) ? @named.fetch(from) : from
        to_node = to.is_a?(String) ? @named.fetch(to) : to
        if to_node.is_a?(Mobilis::Node::GooglePubSub)
          publishes, consumes = to_node.validate_connection!(publish: publish, subscribe: subscribe)
          if from_node.extra_depends_on.any? { |dependency| dependency[:target] == to_node }
            raise ArgumentError, "Declare Pub/Sub publish and subscribe roles in one connect call"
          end
          edge = from_node.has_extra_depends_on(to_node, force_skip_health_checks: force_skip_health_checks)
          edge[:pubsub_publish] = publishes
          edge[:pubsub_subscribe] = consumes
          edge
        elsif to_node.is_a?(Mobilis::Node::Kafka)
          publishes, consumes = to_node.validate_connection!(publish: publish, subscribe: subscribe)
          if from_node.extra_depends_on.any? { |dependency| dependency[:target] == to_node }
            raise ArgumentError, "Declare Kafka publish and subscribe roles in one connect call"
          end
          edge = from_node.has_extra_depends_on(to_node, force_skip_health_checks: force_skip_health_checks)
          edge[:kafka_publish] = publishes
          edge[:kafka_subscribe] = consumes
          if from_node.is_a?(Mobilis::Node::Ruby) && !from_node.models.any? { |model| model.is_a?(Mobilis::Model::RubyGem) && model.name == "rdkafka" }
            from_node.add_gem("rdkafka", version: "= 0.29.0")
            from_node.add_gem("opentelemetry-api", version: "~> 1.11")
          end
          edge
        else
          raise ArgumentError, "publish: and subscribe: require a Google Pub/Sub or Kafka target" if publish || subscribe

          from_node.has_extra_depends_on(to_node, force_skip_health_checks: force_skip_health_checks)
        end
      end

      def named(name)
        @named.fetch(name)
      end
    end
  end
end
