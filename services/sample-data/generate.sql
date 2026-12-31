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
    total    int;
    filling  boolean;
    new_rows int;
    old_rows int;
BEGIN
    WHILE clock_timestamp() < stop_at LOOP
        -- The table fills for two minutes and then drains for two, so that creates and
        -- deletes look different on the dashboard.
        filling := extract(epoch FROM clock_timestamp())::bigint % 240 < 120;
        SELECT count(*) INTO total FROM shipments WHERE order_id >= 900000;
        IF filling THEN
            new_rows := 1 + floor(random() * (pace + 1));
            old_rows := floor(random() * 2);
            -- An occasional burst makes a visible spike.
            IF random() < 0.04 THEN
                new_rows := new_rows + 10 + floor(random() * 20);
            END IF;
        ELSE
            new_rows := floor(random() * 2);
            old_rows := 1 + floor(random() * (pace + 1));
        END IF;
        new_rows := least(new_rows, max_rows - total);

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

        -- Remove delivered shipments first.
        DELETE FROM shipments
        WHERE shipment_id IN (
            SELECT shipment_id FROM shipments
            WHERE order_id >= 900000
            ORDER BY status = 'delivered' DESC, random() LIMIT old_rows);

        COMMIT;
        PERFORM pg_sleep(0.5 + random());
    END LOOP;
END
$$;
