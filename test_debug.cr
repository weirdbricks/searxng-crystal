require "http"

full_path = "/search?q=goat+breeds"
path = full_path.split('?')[0]
query_string = full_path.split('?')[1]? || ""

puts "full_path: #{full_path}"
puts "path: #{path}"
puts "query_string: #{query_string}"

query_params = HTTP::Params.parse(query_string)
puts "q param: #{query_params["q"]?}"
