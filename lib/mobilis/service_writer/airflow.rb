# frozen_string_literal: true

require "fileutils"
require "shellwords"
require "dast"

module Mobilis
  module ServiceWriter
    class Airflow < Mobilis::Base::ServiceWriter
      VERSION = Mobilis::ContainerVersions::AIRFLOW_VERSION
      PYTHON = Mobilis::ContainerVersions::AIRFLOW_PYTHON

      def write
        FileUtils.mkdir_p("dags")
        FileUtils.mkdir_p("../packages")
        packages = realized_node.config_node.each_model_of_type(Mobilis::Model::LocalPythonPackage).to_a.uniq(&:name)
        packages.each { |package| package.write_files("../packages/#{package.name}") }
        realized_node.each_model_of_type(Mobilis::Model::File, &:write_file)
        extras = realized_node.collector ? "[celery,postgres,redis,fab,otel]" : "[celery,postgres,redis,fab]"
        package_paths = packages.map { |pkg| "/opt/airflow/local-packages/#{pkg.name}" }
        isolated = realized_node.config_node.isolated_packages?
        service_name = realized_node.name
        constraint = "https://raw.githubusercontent.com/apache/airflow/constraints-#{VERSION}/constraints-#{PYTHON}.txt"
        requirement = "apache-airflow#{extras}==#{VERSION}"
        document = DAST.build do
          from Mobilis::ContainerVersions::AIRFLOW do
            append_copy "packages", "/opt/airflow/local-packages", chown: "airflow:0"
            append_copy "#{service_name}/validate_dags.py", "/opt/airflow/validate_dags.py", chown: "airflow:0"
            if isolated
              append_run(multiline: false) do
                command "python -m venv /opt/airflow/telemetry-venv"
                unless package_paths.empty?
                  command Shellwords.join(["/opt/airflow/telemetry-venv/bin/pip", "install", "--no-cache-dir", *package_paths])
                end
              end
            end
            pip_install(requirement, *(isolated ? [] : package_paths), constraints: [constraint])
          end
        end
        File.binwrite("Dockerfile", document.to_source)
        File.write("validate_dags.py", <<~PYTHON)
          from airflow.models.dagbag import DagBag

          bag = DagBag(dag_folder="/opt/airflow/dags", include_examples=False)
          assert not bag.import_errors, bag.import_errors
          assert bag.dags, "no DAGs discovered"
          if set(#{realized_node.config_node.each_model_of_type(Mobilis::Model::File).filter_map { |file| File.basename(file.path, ".py") if file.path.start_with?("dags/") }.to_json}) == {"ingest", "aggregate", "report"}:
              assert {"demo_ingest", "demo_aggregate", "demo_report"} <= set(bag.dags)
              ingest = bag.dags["demo_ingest"]
              for upstream in ("normalize_west", "normalize_east"):
                  assert "load" in ingest.task_dict[upstream].downstream_task_ids
              assert "normalize_west" in ingest.task_dict["extract_west"].downstream_task_ids
              assert "normalize_east" in ingest.task_dict["extract_east"].downstream_task_ids
          print("DAG imports, discovery and task dependencies validated")
        PYTHON
        File.write("README.md", <<~MD)
          # #{realized_node.name}

          Generated Airflow #{VERSION} on Python #{PYTHON}. Edit DAGs in `dags/` directly; they are mounted into the parser and workers.
          Edit packages in `../packages/`, then run `../dc_dev build` and `../dc_dev up -d` from this directory. The Docker image installs distributions through pip; it does not depend on Mobilis or PYTHONPATH.
          #{isolated ? "Packages are installed in `/opt/airflow/telemetry-venv` for `@task.external_python` tasks; Airflow keeps its own constrained dependencies." : ""}

          From the project root, independently test packages with `python#{PYTHON} -m venv .venv`,
          `. .venv/bin/activate`, `pip install -e 'packages/PACKAGE[test]'`, and `pytest packages/PACKAGE/tests`.
          Airflow image installs use the Apache Airflow #{VERSION} constraints for Python #{PYTHON}; package dependencies must be compatible with that set.
          The generated admin login is `admin` / `admin` for local demonstration only. Trigger `demo_ingest`, then `demo_aggregate`, then `demo_report`; each DAG must succeed before the next is triggered. Query `demo_sales`, `demo_aggregates`, and `demo_reports` in PostgreSQL to inspect the results.
          Run `../dc_dev exec #{realized_node.name}-worker python /opt/airflow/validate_dags.py` to check DAG imports, discovery and dependencies in the pinned Airflow runtime.
          #{realized_node.collector ? "Native Airflow traces and metrics use the connected collector. Package spans extract Airflow task context and carry DAG, run, task, and attempt attributes. Airflow task spans link to the DAG run with `FOLLOWS_FROM`; worker package spans parent under task spans when Airflow supplies a context carrier. Inspect the connected trace backend to verify exported data." : "No telemetry exporter is configured."}
        MD
      end
    end
  end
end
