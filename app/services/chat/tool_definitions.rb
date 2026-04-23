module Chat
  class ToolDefinitions < Service
    def self.all
      [
        {
          type: "function",
          function: {
            name: "ingredient_lookup",
            description: "Look up FODMAP values for ingredients or foods mentioned by the user or what user ate.",
            parameters: {
              type: "object",
              properties: {
                query: {
                  type: "string",
                  description: "The user's ingredient, food, recipe, FODMAP lookup request or what user ate."
                }
              },
              required: [ "query" ]
            }
          }
        }
      ]
    end
  end
end
