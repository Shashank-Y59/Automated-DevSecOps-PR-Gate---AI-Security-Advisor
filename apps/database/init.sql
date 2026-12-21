CREATE TABLE IF NOT EXISTS orders (
    id SERIAL PRIMARY KEY,
    item VARCHAR(100) NOT NULL CHECK (length(trim(item)) > 0),
    quantity INT NOT NULL CHECK (quantity > 0),
    status VARCHAR(50) NOT NULL DEFAULT 'PROCESSING'
);

INSERT INTO orders (item, quantity, status)
SELECT 'GPU-Node-A100', 2, 'SHIPPED'
WHERE NOT EXISTS (SELECT 1 FROM orders WHERE item = 'GPU-Node-A100');

INSERT INTO orders (item, quantity, status)
SELECT 'NVMe-Storage-2TB', 5, 'PROCESSING'
WHERE NOT EXISTS (SELECT 1 FROM orders WHERE item = 'NVMe-Storage-2TB');
