require "json"

struct SearchResult
  include JSON::Serializable

  property title : String
  property url : String
  property content : String
  property engine : String

  def initialize(@title : String, @url : String, @content : String, @engine : String)
  end
end

struct SearchResponse
  include JSON::Serializable

  property results : Array(SearchResult)
  property query : String
  property number_of_results : Int32

  def initialize(@results : Array(SearchResult), @query : String)
    @number_of_results = @results.size
  end
end
