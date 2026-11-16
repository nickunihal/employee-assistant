
class ResourceExecutor
  def initialize(resource_reader)
    @resource_reader = resource_reader
  end

  def execute(function_name, arguments)
    raise "Unknown resource function: #{function_name}" unless function_name == "read_employee_profile"

    employee_id = arguments.fetch("employee_id")

    @resource_reader.read_employee_profile(employee_id)
  end
end
