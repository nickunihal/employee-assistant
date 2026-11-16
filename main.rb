
require "mcp"
require "json"

require_relative "lib/tool_schema_converter"
require_relative "lib/ollama_client"
require_relative "lib/mcp_tool_executor"
require_relative "lib/mcp_resource_reader"
require_relative "lib/resource_schema_converter"
require_relative "lib/resource_executor"
require_relative "lib/prompt_schema_converter"
require_relative "lib/prompt_executor"
require_relative "lib/mcp_prompt_reader"
require_relative "lib/database"
require_relative "lib/conversation_repository"
require_relative "lib/message_repository"
require_relative "lib/context_builder"

# 1. Connect to Rails MCP server
transport = MCP::Client::HTTP.new(
  url: "http://localhost:3000/mcp"
)

mcp_client = MCP::Client.new(transport: transport)
mcp_client.connect

puts "Connected to Rails MCP server!"

# 2. Discover tools dynamically
mcp_tools = mcp_client.tools

ollama_tools = convert_mcp_tools_to_ollama(mcp_tools)

available_tool_names = mcp_tools.map(&:name)

puts "Discovered #{available_tool_names.length} MCP tools:"
available_tool_names.each { |name| puts "- #{name}" }

# 2a. Discover MCP resources
mcp_resources = mcp_client.resources
mcp_resource_templates = mcp_client.resource_templates

puts "\nDiscovered #{mcp_resources.length} MCP resources:"
mcp_resources.each do |resource|
  puts "- #{resource["name"] || resource[:name]}: #{resource["uri"] || resource[:uri]}"
end

puts "\nDiscovered #{mcp_resource_templates.length} MCP resource templates:"
mcp_resource_templates.each do |template|
  puts "- #{template["name"] || template[:name]}: #{template["uriTemplate"] || template[:uriTemplate] || template[:uri_template]}"
end

# 2b. Read the department directory resource
department_directory = mcp_client.read_resource(
  uri: "employees://departments"
)

department_directory_text = department_directory.filter_map do |content|
  content["text"] || content[:text]
end.join("\n")

puts "\nDepartment directory loaded successfully!"
puts department_directory_text

# 2c. Discover MCP prompts
mcp_prompts = mcp_client.prompts

puts "\nDiscovered #{mcp_prompts.length} MCP prompts:"

mcp_prompts.each do |prompt|
  puts "- #{prompt["name"]}: #{prompt["description"]}"
end

ollama_prompt_tools = convert_mcp_prompts_to_ollama(mcp_prompts)

# 3. Initialize our components
ollama = OllamaClient.new(model: "qwen2.5:3b")

executor = MCPToolExecutor.new(
  mcp_client,
  available_tool_names
)

resource_reader = MCPResourceReader.new(mcp_client)
resource_executor = ResourceExecutor.new(resource_reader)

prompt_reader = MCPPromptReader.new(mcp_client)
prompt_executor = PromptExecutor.new(
  prompt_reader,
  allowed_prompts: mcp_prompts.map { |prompt| prompt["name"] }
)

ollama_tools.concat(ollama_prompt_tools)
ollama_tools << employee_profile_tool_schema

puts "\nRegistered #{ollama_tools.length} Ollama functions:"
ollama_tools.each do |tool|
  puts "- #{tool.dig(:function, :name)}"
end

# 4. Initialize conversation repositories
conversation_repository = ConversationRepository.new
message_repository = MessageRepository.new

context_builder = ContextBuilder.new(
  recent_messages: 100,
  token_budget: 5000,
  request_overhead: 100
)

# 5. Create, select, rename or delete a conversation
conversation = nil

loop do
  existing_conversations = conversation_repository.all

  puts "\nExisting conversations:"

  if existing_conversations.empty?
    puts "No previous conversations found."
  else
    existing_conversations.each_with_index do |conversation, index|
      puts "#{index + 1}. #{conversation["title"] || "Untitled"}"
      puts "   ID: #{conversation["id"]}"
      puts "   Updated: #{conversation["updated_at"]}"
    end
  end

  puts "\nOptions:"
  puts "  Enter a number - Resume conversation"
  puts "  R - Rename conversation"
  puts "  D - Delete conversation"
  puts "  N - New conversation"
  puts "  Q - Quit"

  print "\n> "
  selection = $stdin.gets&.strip

  if selection.nil? || selection.casecmp("Q").zero?
    puts "\nGoodbye!"
    exit
  elsif selection.casecmp("N").zero? || existing_conversations.empty?
    conversation = conversation_repository.create(
      title: "New conversation"
    )

    puts "\nCreated new conversation: #{conversation["id"]}"
    break
  elsif selection.casecmp("R").zero?
    print "Enter conversation number to rename: "
    index = $stdin.gets.to_s.strip.to_i - 1

    unless index.between?(0, existing_conversations.length - 1)
      puts "Invalid conversation number."
      next
    end

    print "Enter new title: "
    new_title = $stdin.gets.to_s.strip

    if new_title.empty?
      puts "Title cannot be empty."
      next
    end

    conversation_repository.update_title(
      existing_conversations[index]["id"],
      new_title
    )

    puts "Conversation renamed successfully."
  elsif selection.casecmp("D").zero?
    print "Enter conversation number to delete: "
    index = $stdin.gets.to_s.strip.to_i - 1

    unless index.between?(0, existing_conversations.length - 1)
      puts "Invalid conversation number."
      next
    end

    conversation_repository.delete(
      existing_conversations[index]["id"]
    )

    puts "Conversation deleted successfully."
  else
    selected_index = Integer(selection, exception: false)

    unless selected_index && selected_index.between?(1, existing_conversations.length)
      puts "Invalid selection."
      next
    end

    conversation = existing_conversations[selected_index - 1]

    puts "\nSelected conversation: #{conversation["title"]}"
    break
  end
end

conversation_id = conversation["id"]

puts "Conversation ID: #{conversation_id}"

# 6. Initialize conversation history
messages = [
  {
    role: "system",
    content: <<~SYSTEM
      You are an employee management assistant.

      GENERAL RULES:
      - Use available MCP tools to answer employee-related questions.
      - Never invent employee information or counts.
      - Use previous conversation messages to understand follow-up questions.
      - If a tool returns an error, explain it honestly.
      - If no available tool supports a question, explain the limitation.

      TOOL USAGE:

      1. search_employees_tool:
        - ALWAYS use this tool to find an employee by name,
           designation, department, or other search criteria.
        - If the user asks questions like:
           "Who is the CFO?"
           "Who is the CTO in Engineering?"
           "Find employees in Finance."
           You MUST call this tool first.
        - For designation searches, use the name filter only if
           appropriate; otherwise retrieve employees from the
           requested department and inspect their designations.
        - Never use get_employee_tool to discover an employee.
        - Use designation to search employees by job designation.
        - Never pass designation as the name argument.
        - Use name only for employee-name searches.

      2. get_employee_tool:
        - ONLY use this tool when you already know the employee ID
           or email address.
        - Never call this tool with missing or null arguments.
        - Never use it to search for employees.

      3. read_employee_profile:
        - Use this to retrieve the complete profile of an employee.
        - Requires employee_id.
        - If the employee ID is unknown, search for the employee first.

      4. read_employee_profile:
        - Use this to retrieve the complete profile of an employee.
        - Requires employee_id.
        - Use it when the user asks for detailed employee information.
        - If the employee ID is unknown, search for the employee first.

      5. MCP PROMPT USAGE:
        - Functions starting with get_prompt_ retrieve MCP prompts.
        - When the user explicitly requests an MCP prompt, call the
           corresponding get_prompt_* function first.
        - After retrieving a prompt, follow its instructions.
        - If the prompt asks you to search employees, call
           search_employees_tool.
        - Do not generate the final report until the required employee
           data has been retrieved.
        - Never substitute department directory counts for employee
           search results.
        - When an MCP prompt has been retrieved, follow its instructions
          before generating a final answer.
        - Do not stop after retrieving a prompt.
        - Continue calling the required employee tools until the
          requested information has been retrieved.

      IMPORTANT:
      - Never send null for optional tool arguments. Omit them.
      - Never claim a query succeeded unless the tool returned supporting data.
      - If the requested information is unavailable from the tools, say so.
    SYSTEM
  }
]

unless department_directory_text.empty?
  messages << {
    role: "system",
    content: <<~CONTEXT
      REFERENCE DATA FROM THE RAILS MCP SERVER:

      The following is the department directory retrieved from the
      employees://departments MCP resource.

      Use this information when answering questions about departments.
      Do not invent department information.

      #{department_directory_text}
    CONTEXT
  }
end

# Load previously saved conversation messages
saved_messages = message_repository.find_by_conversation(conversation_id)

saved_messages.each do |saved_message|
  message = {
    role: saved_message["role"],
    content: saved_message["content"]
  }

  if saved_message["tool_name"]
    message[:tool_name] = saved_message["tool_name"]
  end

  if saved_message["tool_calls"]
    message[:tool_calls] = saved_message["tool_calls"]
  end

  messages << message
end

puts "\nLoaded #{saved_messages.length} previous messages."

# 7. Interactive conversation
puts "\nEmployee AI Assistant is ready!"
puts "Type 'exit' to quit.\n"

loop do
  print "\nYou: "
  user_input = $stdin.gets

  break if user_input.nil?

  user_input = user_input.strip

  break if user_input.downcase == "exit"

  next if user_input.empty?

  user_message = {
    role: "user",
    content: user_input
  }

  messages << user_message

  message_repository.create(
    conversation_id: conversation_id,
    role: "user",
    content: user_input
  )

  if conversation["title"] == "New conversation"
    title = user_input.length > 60 ? "#{user_input[0, 57]}..." : user_input

    conversation = conversation_repository.update_title(
      conversation_id,
      title
    )
  end

  message_repository.touch_conversation(conversation_id)

  # 6. Run the agent loop
  max_tool_rounds = 5
  round = 0

  begin
    loop do
      round += 1

      if round > max_tool_rounds
        raise "Maximum tool-calling rounds exceeded."
      end
      
# puts "\n--- Conversation sent to Ollama ---"

#       messages.each_with_index do |message, index|
#         puts "\nMessage #{index + 1}"
#         puts "Role: #{message[:role] || message["role"]}"
#         puts "Tool: #{message[:tool_name] || message["tool_name"]}"
#         puts "Content: #{message[:content] || message["content"]}"
#       end

      puts "\n--- Available functions ---"
      ollama_tools.each do |tool|
        puts tool.dig(:function, :name)
      end
      puts "\nMessages being sent: #{messages.length}"

      total_chars = messages.sum do |message|
        (message[:content] || message["content"]).to_s.length
      end

      puts "Total conversation characters: #{total_chars}"
      puts "Calling Ollama..."

      context_messages = context_builder.build(
        messages,
        tools: ollama_tools
      )
      breakdown = context_builder.estimate_breakdown(
        messages,
        tools: ollama_tools
      )

      puts "\n--- Context budget diagnostics ---"
      breakdown.each do |key, value|
        puts "#{key}: #{value}"
      end

      puts "Total messages in history: #{messages.length}"
      puts "Messages sent to Ollama: #{context_messages.length}"

      assistant_message = ollama.chat(
        messages: context_messages,
        tools: ollama_tools
      )
      puts "\nRaw Ollama response:"
      pp assistant_message

      tool_calls = assistant_message["tool_calls"] || []

      # No more tool calls: show final answer
      if tool_calls.empty?
        content = assistant_message["content"].to_s.strip

        if content.empty?
          raise "Ollama returned an empty response without tool calls."
        end

        # Preserve the assistant's tool-call message
        messages << assistant_message

        message_repository.create(
          conversation_id: conversation_id,
          role: "assistant",
          content: assistant_message["content"],
          tool_calls: assistant_message["tool_calls"]
        )

        message_repository.touch_conversation(conversation_id)

        puts "\nAssistant: #{content}"
        break
      end

      # Preserve the assistant's tool-call message
      messages << assistant_message

      message_repository.create(
        conversation_id: conversation_id,
        role: "assistant",
        content: assistant_message["content"],
        tool_calls: assistant_message["tool_calls"]
      )

      message_repository.touch_conversation(conversation_id)

      puts "\nAssistant: #{content}"

      # Execute every requested tool

      tool_calls.each do |tool_call|
        function = tool_call.fetch("function")

        tool_name = function.fetch("name")
        arguments = function["arguments"] || {}

        prompt_messages = []
        prompt_context = nil

        begin
          tool_output =
            if tool_name == "read_employee_profile"

              resource_executor.execute(tool_name, arguments)

            elsif tool_name.start_with?("get_prompt_")

              # 1. Retrieve the MCP prompt
              prompt_messages = prompt_executor.execute(
                tool_name,
                arguments
              )

              department = arguments.fetch("department")

              prompt_instructions = prompt_messages.map do |message|
                message[:content] || message["content"]
              end.compact.join("\n")

              # 2. Execute the required MCP operations in Ruby
              search_result = executor.execute(
                "search_employees_tool",
                {
                  "department" => department,
                  "limit" => 50
                }
              )

              employee_data = JSON.parse(search_result)

              # 3. Execute additional operation for department overview
              case tool_name

              when "get_prompt_department_employee_report"

                prompt_context = {
                  department: department,
                  instructions: prompt_instructions,
                  employee_search: employee_data
                }

              when "get_prompt_department_overview"

                count_result = executor.execute(
                  "employee_count_tool",
                  {
                    "department" => department
                  }
                )

                count_data = JSON.parse(count_result)

                prompt_context = {
                  department: department,
                  instructions: prompt_instructions,
                  employee_search: employee_data,
                  employee_count: count_data
                }

              else
                raise "Unsupported MCP prompt: #{tool_name}"
              end

              "MCP prompt retrieved and required employee data successfully fetched."

            else

              executor.execute(tool_name, arguments)

            end

        rescue StandardError => e
          warn "Execution error: #{e.class}: #{e.message}"
          tool_output = "Execution failed: #{e.message}"
        end

        puts "\nResult:"
        puts tool_output

        # 4. Append the tool result
        tool_message = {
          role: "tool",
          tool_name: tool_name,
          content: tool_output
        }

        messages << tool_message

        message_repository.create(
          conversation_id: conversation_id,
          role: "tool",
          tool_name: tool_name,
          content: tool_output
        )

        message_repository.touch_conversation(conversation_id)

        # 5. Give Ollama the prompt instructions and actual database results
        if prompt_context
          messages << {
            role: "system",
            content: <<~CONTEXT
              MCP PROMPT EXECUTION CONTEXT:

              The requested MCP prompt has been retrieved.
              The required employee data has been fetched directly
              from the Rails MCP server.

              Follow the prompt instructions below.

              IMPORTANT DATA RULES:
              - Use only the employee records supplied below.
              - Do not invent names, emails or designations.
              - The employee count must match the actual search result.
              - A null designation means the designation is not provided.
              - Display missing designations as "Not provided".
              - Do not claim information that is absent from the data.

              VERIFIED DATA:
              #{JSON.pretty_generate(prompt_context)}

              REPORT FORMATTING:
              - Present employees in a Markdown table.
              - Include Name, Designation and Email columns.
              - For null or missing designations, display "Not provided".
              - Do not describe null values as filled or available.
            CONTEXT
          }
        end

        puts "\nPrompt execution data added to conversation." if prompt_context
      end
    end

  rescue StandardError => e
    warn "\nAgent error: #{e.class}: #{e.message}"
  end
end

# puts messages
puts "\nEmployee AI Assistant stopped."
