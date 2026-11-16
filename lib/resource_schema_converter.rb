
def employee_profile_tool_schema
  {
    type: "function",
    function: {
      name: "read_employee_profile",
      description: "Read the complete profile of an employee using their employee ID.",
      parameters: {
        type: "object",
        properties: {
          employee_id: {
            type: "integer",
            description: "The ID of the employee whose profile is required."
          }
        },
        required: ["employee_id"]
      }
    }
  }
end
