-- Order settlement & stock reservation relational schema (PostgreSQL)

CREATE TABLE orders (
    order_id            VARCHAR(64) PRIMARY KEY,
    customer_id         VARCHAR(64) NOT NULL,
    discount_tier       VARCHAR(32) NOT NULL CHECK (discount_tier IN ('STANDARD', 'VIP', 'BLACK_GOLD')),
    region_code         VARCHAR(16) NOT NULL,
    subtotal_cents      INTEGER NOT NULL CHECK (subtotal_cents >= 0),
    discount_cents      INTEGER NOT NULL CHECK (discount_cents >= 0),
    tax_cents           INTEGER NOT NULL CHECK (tax_cents >= 0),
    final_payable_cents INTEGER NOT NULL CHECK (final_payable_cents >= 0),
    applied_strategy    VARCHAR(64) NOT NULL,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE order_items (
    id                  BIGSERIAL PRIMARY KEY,
    order_id            VARCHAR(64) NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
    sku                 VARCHAR(64) NOT NULL,
    category            VARCHAR(32) NOT NULL DEFAULT 'general',
    unit_price_cents    INTEGER NOT NULL CHECK (unit_price_cents >= 0),
    quantity            INTEGER NOT NULL CHECK (quantity > 0)
);

CREATE TABLE inventory_reservations (
    reservation_id      VARCHAR(96) PRIMARY KEY,
    order_id            VARCHAR(64) NOT NULL REFERENCES orders(order_id),
    status              VARCHAR(24) NOT NULL CHECK (status IN ('RESERVED', 'COMMITTED', 'ROLLED_BACK')),
    reserved_at         TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
