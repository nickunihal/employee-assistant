
require "sinatra"
require "json"

require_relative "lib/database"
require_relative "lib/conversation_repository"
require_relative "lib/message_repository"

set :bind, "0.0.0.0"
set :port, 4567

conversation_repository = ConversationRepository.new
message_repository = MessageRepository.new

# Development CORS configuration for the React frontend
before do
  headers(
    "Access-Control-Allow-Origin" => "http://localhost:5173",
    "Access-Control-Allow-Methods" => "GET, POST, PATCH, DELETE, OPTIONS",
    "Access-Control-Allow-Headers" => "Content-Type"
  )
end

options "*" do
  204
end

helpers do
  def json_response(data)
    content_type :json
    JSON.generate(data)
  end

  def parse_json_body
    JSON.parse(request.body.read)
  rescue JSON::ParserError
    halt 400, json_response(error: "Invalid JSON request body")
  end
end

# Health check
get "/health" do
  json_response(
    status: "ok",
    service: "employee-assistant"
  )
end

# List conversations
get "/api/conversations" do
  conversations = conversation_repository.all

  json_response(conversations)
end

# Create conversation
post "/api/conversations" do
  body = parse_json_body

  title = body["title"]

  conversation = conversation_repository.create(
    title: title
  )

  status 201
  json_response(conversation)
end

# Get conversation
get "/api/conversations/:id" do
  conversation = conversation_repository.find(params[:id])

  halt 404, json_response(error: "Conversation not found") unless conversation

  json_response(conversation)
end

# Get conversation messages
get "/api/conversations/:id/messages" do
  conversation = conversation_repository.find(params[:id])

  halt 404, json_response(error: "Conversation not found") unless conversation

  messages = message_repository.find_by_conversation(params[:id])

  json_response(messages)
end

# Rename conversation
patch "/api/conversations/:id" do
  body = parse_json_body
  title = body["title"].to_s.strip

  halt 422, json_response(error: "Title cannot be empty") if title.empty?

  conversation = conversation_repository.update_title(
    params[:id],
    title
  )

  halt 404, json_response(error: "Conversation not found") unless conversation

  json_response(conversation)
end

# Delete conversation
delete "/api/conversations/:id" do
  conversation = conversation_repository.find(params[:id])

  halt 404, json_response(error: "Conversation not found") unless conversation

  conversation_repository.delete(params[:id])

  status 204
  body ""
end
