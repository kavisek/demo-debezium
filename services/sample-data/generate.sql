-- Runs for 50 seconds and commits after each step, so that Debezium streams the
-- changes as they happen. Sample rows use order IDs from 900000. Other rows are
-- never changed.
DO $$
DECLARE
    cities   CONSTANT text[] := ARRAY['Toronto', 'Vancouver', 'Montreal', 'Calgary', 'Halifax', 'Ottawa', 'Winnipeg'];
    max_rows CONSTANT int := 200;
    stop_at  CONSTANT timestamptz := clock_timestamp() + interval '50 seconds';
    -- Some minutes are busier than others.
    pace     CONSTANT int := 1 + floor(random() * 5);
    new_rows int;
BEGIN
    WHILE clock_timestamp() < stop_at LOOP
        new_rows := floor(random() * (pace + 1));
        -- An occasional burst makes a visible spike.
        IF random() < 0.04 THEN
            new_rows := new_rows + 10 + floor(random() * 20);
        END IF;

        INSERT INTO shipments (order_id, origin, destination)
        SELECT 900000 + floor(random() * 100000)::bigint,
               cities[1 + floor(random() * array_length(cities, 1))::int],
               cities[1 + floor(random() * array_length(cities, 1))::int]
        FROM generate_series(1, new_rows);

        -- Move a few shipments to their next status.
        UPDATE shipments
        SET status = CASE status WHEN 'pending' THEN 'in_transit' ELSE 'delivered' END
        WHERE shipment_id IN (
            SELECT shipment_id FROM shipments
            WHERE order_id >= 900000 AND status <> 'delivered'
            ORDER BY random() LIMIT floor(random() * (pace + 2))::int);

        -- Remove some delivered shipments.
        DELETE FROM shipments
        WHERE shipment_id IN (
            SELECT shipment_id FROM shipments
            WHERE order_id >= 900000 AND status = 'delivered'
            ORDER BY random() LIMIT floor(random() * pace)::int);

        -- Keep the table small, however long the cluster runs.
        DELETE FROM shipments
        WHERE shipment_id IN (
            SELECT shipment_id FROM shipments
            WHERE order_id >= 900000
            ORDER BY shipment_id DESC OFFSET max_rows);

        COMMIT;
        PERFORM pg_sleep(0.5 + random());
    END LOOP;
END
$$;
