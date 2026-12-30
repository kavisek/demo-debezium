-- Runs only when the database volume is empty.
CREATE TABLE public.shipments (
    shipment_id  BIGSERIAL PRIMARY KEY,
    order_id     BIGINT      NOT NULL,
    origin       TEXT        NOT NULL,
    destination  TEXT        NOT NULL,
    status       TEXT        NOT NULL DEFAULT 'pending',
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Include the full previous row in update and delete events.
ALTER TABLE public.shipments REPLICA IDENTITY FULL;

INSERT INTO public.shipments (order_id, origin, destination, status) VALUES
    (1001, 'Toronto',   'Vancouver', 'delivered'),
    (1002, 'Montreal',  'Calgary',   'in_transit'),
    (1003, 'Vancouver', 'Halifax',   'pending');
