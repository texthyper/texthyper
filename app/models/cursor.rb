# Keyset pagination for the API: the cursor is the (saved_at, id) of the
# last row, base64 so clients treat it as opaque.
module Cursor
  module_function

  def page(scope, cursor, limit:)
    if cursor.present?
      saved_at, id = decode(cursor)
      scope = scope.where("(articles.saved_at, articles.id) < (?, ?)", saved_at, id) if saved_at
    end
    scope.limit(limit).to_a
  end

  def next(rows, limit:)
    return nil if rows.size < limit
    last = rows.last
    Base64.urlsafe_encode64("#{last.saved_at.utc.iso8601(6)}|#{last.id}", padding: false)
  end

  def decode(cursor)
    saved_at, id = Base64.urlsafe_decode64(cursor.to_s).split("|", 2)
    [ Time.iso8601(saved_at), id.to_i ]
  rescue ArgumentError
    [ nil, nil ]
  end
end
