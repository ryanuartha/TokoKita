update public.products
set image_path =
  'https://rqvsmcxykcmwzepaumzu.supabase.co/storage/v1/object/public/product-images/seed/'
  || substring(image_path from length('assets/images/') + 1)
where image_path like 'assets/images/%';

update public.promotions
set image_path =
  'https://rqvsmcxykcmwzepaumzu.supabase.co/storage/v1/object/public/product-images/seed/'
  || substring(image_path from length('assets/images/') + 1)
where image_path like 'assets/images/%';

update public.order_items
set image_path =
  'https://rqvsmcxykcmwzepaumzu.supabase.co/storage/v1/object/public/product-images/seed/'
  || substring(image_path from length('assets/images/') + 1)
where image_path like 'assets/images/%';
