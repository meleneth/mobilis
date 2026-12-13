#!/usr/bin/env ruby
# frozen_string_literal: true

require "mobilis"

Mobilis::DSL.generate("cpp-postgres") do
  api = cpp_http("engine", port: 12333)
  connect from: api, to: postgres("store")
  cpp_http("standalone", port: 12334)
end
