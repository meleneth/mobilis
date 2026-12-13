# frozen_string_literal: true

require "fileutils"
require "dast"

module Mobilis
  module ServiceWriter
    class CppHTTP < Mobilis::Base::ServiceWriter
      def write
        database = !realized_node.database.nil?
        port = realized_node.exposed_port_no
        FileUtils.mkdir_p("src")
        File.write("src/main.cpp", main_source(database, port))
        File.write("CMakeLists.txt", cmake_source(database))
        File.write(".gitignore", "/build/\n")
        build_packages = %w[g++ cmake ninja-build pkg-config libcpp-httplib-dev]
        build_packages << "libpq-dev" if database
        runtime_packages = %w[ca-certificates curl libstdc++6 libcpp-httplib-dev]
        runtime_packages << "libpq5" if database
        document = DAST.build do
          from Mobilis::ContainerVersions::DEBIAN, as: "build" do
            apt_install build_packages, upgrade: false
            workdir "/src"
            append_copy ".", "."
            append_run "cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release && cmake --build build && ctest --test-dir build --output-on-failure --no-tests=error"
          end
          from Mobilis::ContainerVersions::DEBIAN do
            apt_install runtime_packages, upgrade: false
            append_copy "/src/build/service", "/usr/local/bin/service", from: "build"
            user "65532:65532"
            expose port
            cmd ["/usr/local/bin/service"]
          end
        end
        File.binwrite("Dockerfile", document.to_source)
        realized_node.each_model_of_type(Mobilis::Model::File, &:write_file)
      end

      private

      def cmake_source(database)
        <<~CMAKE
          cmake_minimum_required(VERSION 3.20)
          project(mobilis_service LANGUAGES CXX)
          find_package(PkgConfig REQUIRED)
          pkg_check_modules(HTTP REQUIRED IMPORTED_TARGET cpp-httplib)
          add_executable(service src/main.cpp)
          target_compile_features(service PRIVATE cxx_std_20)
          target_compile_options(service PRIVATE -Wall -Wextra -Wpedantic -Werror)
          target_link_libraries(service PRIVATE PkgConfig::HTTP)
          #{database ? "find_package(PostgreSQL REQUIRED)\ntarget_link_libraries(service PRIVATE PostgreSQL::PostgreSQL)" : ""}
          enable_testing()
          add_test(NAME self_test COMMAND service --self-test)
        CMAKE
      end

      def main_source(database, port)
        <<~CPP
          #include <httplib.h>
          #include <cstdlib>
          #include <charconv>
          #include <string_view>
          #include <memory>
          #{database ? "#include <libpq-fe.h>" : ""}

          namespace {
          #{database ? postgres_source : "bool ready() { return true; }"}

          int parse_port(std::string_view value) {
              int port = 0;
              const auto [end, error] = std::from_chars(value.data(), value.data() + value.size(), port);
              return error == std::errc{} && end == value.data() + value.size() && port > 0 && port <= 65535 ? port : 0;
          }
          }

          int main(int argc, char** argv) {
              if (argc == 2 && std::string_view(argv[1]) == "--self-test") {
                  return parse_port("12333") == 12333 && parse_port("bad") == 0 &&
                         parse_port("65536") == 0 ? 0 : 1;
              }
              const char* value = std::getenv("PORT");
              const int port = value ? parse_port(value) : #{port};
              if (port == 0) return 1;
              httplib::Server server;
              server.Get("/health", [](const httplib::Request&, httplib::Response& response) {
                  response.set_content(R"JSON({"status":"ok"})JSON", "application/json");
              });
              server.Get("/ready", [](const httplib::Request&, httplib::Response& response) {
                  const bool healthy = ready();
                  response.status = healthy ? 200 : 503;
                  response.set_content(healthy ? R"JSON({"status":"ok"})JSON" : R"JSON({"status":"unavailable"})JSON", "application/json");
              });
              return server.listen("0.0.0.0", port) ? 0 : 1;
          }
        CPP
      end

      def postgres_source
        <<~CPP
          bool ready() {
              const char* url = std::getenv("DATABASE_URL");
              if (!url || !*url) return false;
              const char* keys[] = {"dbname", "connect_timeout", "options", nullptr};
              const char* values[] = {url, "2", "-c statement_timeout=1000", nullptr};
              std::unique_ptr<PGconn, decltype(&PQfinish)> connection(
                  PQconnectdbParams(keys, values, 1), PQfinish);
              if (!connection || PQstatus(connection.get()) != CONNECTION_OK) return false;
              std::unique_ptr<PGresult, decltype(&PQclear)> result(
                  PQexec(connection.get(), "SELECT 1"), PQclear);
              return result && PQresultStatus(result.get()) == PGRES_TUPLES_OK &&
                     PQntuples(result.get()) == 1 && PQnfields(result.get()) == 1 &&
                     !PQgetisnull(result.get(), 0, 0) &&
                     std::string_view(PQgetvalue(result.get(), 0, 0)) == "1";
          }
        CPP
      end
    end
  end
end
