
require "net/http"
require "json"
require "uri"

class OllamaClient
  def initialize(model: "qwen2.5:3b")
    @model = model
    @url = URI("http://localhost:11434/api/chat")
  end

  def chat(messages:, tools:)
    http = Net::HTTP.new(@url.host, @url.port)
    http.open_timeout = 10
    http.read_timeout = 600
    http.write_timeout = 60

    request = Net::HTTP::Post.new(@url)
    request["Content-Type"] = "application/json"

    request.body = JSON.generate(
      model: @model,
      messages: messages,
      tools: tools,
      stream: false,
      options: {
        num_ctx: 8192,
        num_predict: 1000
      }
    )

    response = http.request(request)

    unless response.is_a?(Net::HTTPSuccess)
      raise "Ollama error: #{response.code} - #{response.body}"
    end

    parsed_response = JSON.parse(response.body)

  puts "\n--- Ollama token usage ---"
  puts "Prompt tokens: #{parsed_response["prompt_eval_count"]}"
  puts "Generated tokens: #{parsed_response["eval_count"]}"
  puts "Total tokens: #{parsed_response["prompt_eval_count"].to_i + parsed_response["eval_count"].to_i}"
  puts "Total duration: #{parsed_response["total_duration"]}"
  puts "Load duration: #{parsed_response["load_duration"]}"

    parsed_response.fetch("message")
  end
end
