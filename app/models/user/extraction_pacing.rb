# Caps how fast one account can make the server fetch pages, whatever the
# way in (apps, API, MCP, imports, retries). Nothing is refused: past a
# burst, each extraction waits its turn. Imports and bulk retries have a
# pace of their own, so a new save never waits behind a library.
module User::ExtractionPacing
  PACES = {
    save: { burst: 120, every: 10.seconds },
    bulk: { burst: 100, every: 3.seconds }
  }.freeze

  # Takes the account's next turn and returns how long from now it is. One
  # UPDATE, so saves at the same moment can't take the same turn.
  def reserve_extraction(pace)
    burst, every = PACES.fetch(pace).values_at(:burst, :every)
    column = "#{pace}_extractions_paced_until"
    now = Time.current
    sql = User.sanitize_sql([ <<~SQL, { id:, every: every.to_i, idle_since: now - burst * every } ])
      UPDATE users SET #{column} = GREATEST(#{column}, :idle_since) + :every * INTERVAL '1 second'
      WHERE id = :id RETURNING #{column}
    SQL
    # Not select_value: the query cache would answer it without running it.
    turn = User.lease_connection.exec_query(sql).cast_values.first
    [ turn.in_time_zone("UTC") - now, 0 ].max.seconds
  end
end
