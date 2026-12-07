#!/usr/bin/env ruby
# frozen_string_literal: true

require "mobilis"

# This base gives the development Rails service host port 12333.
Mobilis::DSL.generate("microhound", starting_port: 12_203) do
  app = rails("microhound", primary_database: postgres("microhound-db")) do |service|
    # Rails' full-stack defaults install Turbo and Stimulus.
    service.use_haml!
    service.add_gem("haml-rails")
    service.use_rspec!
    service.add_gem("simplecov", group: "test")
    service.write_file(".simplecov", "SimpleCov.start \"rails\"\n")
  end

  collector = otel_collector("otel-collector")
  traces = jaeger("jaeger")
  metrics = prometheus("prometheus")
  logs = loki("loki")
  dashboard = grafana("grafana")
  alloy("alloy", loki: logs)

  connect from: app, to: collector
  connect from: collector, to: traces
  connect from: metrics, to: collector
  connect from: dashboard, to: metrics
  connect from: dashboard, to: logs
end
