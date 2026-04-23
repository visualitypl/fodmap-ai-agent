Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  root "chats#show"
  post "chat" => "chats#create", as: :chat_message
  delete "chat" => "chats#destroy", as: :reset_chat
end
