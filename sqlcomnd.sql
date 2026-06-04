DELETE FROM order_items WHERE product_id NOT IN (SELECT id FROM products);

ALTER TABLE order_items 
ADD CONSTRAINT order_items_product_id_fkey 
FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE RESTRICT;


UPDATE products SET stock = 0 WHERE stock < 0;
ALTER TABLE products ADD CONSTRAINT products_stock_check CHECK (stock >= 0);

DELETE FROM customers a USING customers b 
WHERE a.id < b.id AND a.email = b.email;
ALTER TABLE customers ADD CONSTRAINT customers_email_unique UNIQUE (email);


UPDATE shipments SET delivered_date = shipped_date WHERE delivered_date < shipped_date;
ALTER TABLE shipments ADD CONSTRAINT check_shipment_dates CHECK (delivered_date >= shipped_date);


UPDATE products SET price = 0 WHERE price < 0;
UPDATE products SET cost = 0 WHERE cost < 0;
ALTER TABLE products ADD CONSTRAINT check_products_prices CHECK (price >= 0 AND cost >= 0);

UPDATE payments SET amount = 0 WHERE amount < 0;
ALTER TABLE payments ADD CONSTRAINT check_payments_amount CHECK (amount >= 0);


UPDATE order_items SET discount_applied = 0 WHERE discount_applied < 0;
UPDATE order_items SET discount_applied = 100 WHERE discount_applied > 100;
ALTER TABLE order_items ADD CONSTRAINT check_discount_range CHECK (discount_applied >= 0 AND discount_applied <= 100);


CREATE INDEX IF NOT EXISTS idx_orders_customer_id ON orders(customer_id);
CREATE INDEX IF NOT EXISTS idx_order_items_order_id ON order_items(order_id);
CREATE INDEX IF NOT EXISTS idx_payments_order_id ON payments(order_id);
CREATE INDEX IF NOT EXISTS idx_shopping_cart_customer_id ON shopping_cart(customer_id);
CREATE INDEX IF NOT EXISTS idx_reviews_product_id ON reviews(product_id);


CREATE OR REPLACE FUNCTION public.update_order_total_func()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
DECLARE
    target_order_id integer;
BEGIN
    IF TG_OP = 'DELETE' THEN
        target_order_id := OLD.order_id;
    ELSE
        target_order_id := NEW.order_id;
    END IF;

    UPDATE orders
    SET total_amount = (
        SELECT COALESCE(SUM(quantity * price_at_moment * (1 - discount_applied/100.0)), 0)
        FROM order_items
        WHERE order_id = target_order_id
    )
    WHERE id = target_order_id;
    
    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    ELSE
        RETURN NEW;
    END IF;
END;
$function$


DROP TRIGGER IF EXISTS update_order_total_trigger ON order_items;

CREATE TRIGGER update_order_total_trigger 
AFTER INSERT OR UPDATE OR DELETE ON order_items 
FOR EACH ROW EXECUTE FUNCTION update_order_total_func();


CREATE OR REPLACE VIEW public.customer_lifetime_value AS
 SELECT c.id AS customer_id,
    c.email,
    COALESCE(sum(p.amount), 0) AS lifetime_value,
    count(DISTINCT o.id) AS total_orders
   FROM customers c
     LEFT JOIN orders o ON c.id = o.customer_id AND o.status::text = 'completed'::text
     LEFT JOIN payments p ON o.id = p.order_id AND p.status::text = 'completed'::text
  GROUP BY c.id, c.email;