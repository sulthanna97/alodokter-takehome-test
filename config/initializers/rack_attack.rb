class Rack::Attack
  # Rate limit IP addresses to 5 requests per 10 seconds for /appointments
  throttle("req/ip/appointments", limit: 5, period: 10.seconds) do |req|
    if req.path == "/appointments" && req.post?
      req.ip
    end
  end

  # Respond with 429 Too Many Requests
  self.throttled_responder = lambda do |env|
    [ 429, { "Content-Type" => "application/json" }, [ { error: "Too many requests. Please try again later." }.to_json ] ]
  end
end
