require "http/client"
require "json"

class QwantEngine < Engine
  def name : String
    "qwant"
  end

  def search(query : String, count : Int32) : Array(SearchResult)?
    return nil if suspended?

    begin
      client = HTTP::Client.new("api.qwant.com", tls: true)
      client.read_timeout = 10.seconds
      client.connect_timeout = 10.seconds

      headers = HTTP::Headers{"User-Agent" => "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36"}
      path = "/v3/search/web?q=#{URI.encode_www_form(query)}&count=#{count}"
      response = client.get(path, headers: headers)

      if response.status_code == 429
        suspend(1.hour)
        return nil
      end

      return nil unless response.status_code == 200

      data = JSON.parse(response.body)
      results = [] of SearchResult

      if result_obj = data["data"]?.try(&.as_h?)
        if results_array = result_obj["results"]?.try(&.as_a?)
          results_array.first(count).each do |item|
            title = item["title"]?.try(&.as_s) || ""
            url = item["url"]?.try(&.as_s) || ""
            content = item["desc"]?.try(&.as_s) || ""

            next if url.empty?

            results << SearchResult.new(title, url, content, name)
          end
        end
      end

      results.size > 0 ? results : nil
    rescue ex
      Log.error { "Qwant search failed: #{ex.message}" }
      nil
    end
  end
end
