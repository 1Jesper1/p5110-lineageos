# system_heap.c (after k612-lazy-sync-patch.py): recycle the pages of freed large buffers. usage: python3 k612-heap-pool-patch.py in.c out.c
import sys
s=open(sys.argv[1]).read()
def r(a,b):
    global s
    assert s.count(a)==1,(s.count(a),a[:70]); s=s.replace(a,b)
r("#include <linux/platform_device.h>\n","#include <linux/platform_device.h>\n#include <linux/kthread.h>\n#include <linux/sizes.h>\n#include <linux/shrinker.h>\n#include <linux/spinlock.h>\n#include <linux/vmstat.h>\n")
r("""static void system_heap_dma_buf_release(""","""/*
 * Pages of freed large buffers (>= 1 MB) are kept, zeroed and written back by a low priority thread, so
 * that the next screen buffer needs neither in the caller. At most pool_mb MB, given back under memory
 * pressure. 0 = off, at run time (pages already kept go with: echo 2 > /proc/sys/vm/drop_caches).
 */
static unsigned int pool_mb;
module_param(pool_mb, uint, 0644);
static unsigned long pool_hit, pool_miss;	/* pages of large buffers, for measurements */
module_param(pool_hit, ulong, 0444);
module_param(pool_miss, ulong, 0444);

static DEFINE_SPINLOCK(pool_lock);
static struct list_head pool_clean[NUM_ORDERS];	/* zeroed, no dirty cache lines */
static LIST_HEAD(pool_dirty);			/* old contents: only the thread may take these */
static unsigned long pool_pages;		/* both lists and the block being cleaned */
static struct kthread_worker *pool_worker;

static void pool_account(struct page *page, long sign)
{
	mod_node_page_state(page_pgdat(page), NR_KERNEL_MISC_RECLAIMABLE,
			    sign * (long)compound_nr(page));
}

/* A returned page has page_private 1: no write-back needed. */
static struct page *pool_take(unsigned long size, unsigned int max_order)
{
	struct page *page = NULL;
	int i;

	if (!READ_ONCE(pool_mb))
		return NULL;

	spin_lock(&pool_lock);
	for (i = 0; i < NUM_ORDERS && !page; i++) {
		if (size < (PAGE_SIZE << orders[i]) || max_order < orders[i])
			continue;
		page = list_first_entry_or_null(&pool_clean[i], struct page, lru);
	}
	if (page) {
		list_del(&page->lru);
		pool_pages -= compound_nr(page);
	}
	spin_unlock(&pool_lock);

	if (page) {
		pool_account(page, -1);
		set_page_private(page, 1);
	}
	return page;
}

static bool pool_put(struct page *page)
{
	unsigned long max = (unsigned long)READ_ONCE(pool_mb) << (20 - PAGE_SHIFT);
	bool ok;

	if (page_count(page) != 1)
		return false;

	spin_lock(&pool_lock);
	ok = pool_pages + compound_nr(page) <= max;
	if (ok) {
		pool_pages += compound_nr(page);
		list_add_tail(&page->lru, &pool_dirty);
	}
	spin_unlock(&pool_lock);
	if (ok)
		pool_account(page, 1);
	return ok;
}

static void pool_clean_fn(struct kthread_work *work)
{
	struct device *dev = &heap_pdev->dev;
	struct page *page;
	dma_addr_t addr;
	int i;

	for (;;) {
		spin_lock(&pool_lock);
		page = list_first_entry_or_null(&pool_dirty, struct page, lru);
		if (page)
			list_del(&page->lru);
		spin_unlock(&pool_lock);
		if (!page)
			return;

		for (i = 0; i < compound_nr(page); i++) {
			clear_highpage(page + i);
			cond_resched();
		}
		addr = dma_map_page(dev, page, 0, page_size(page), DMA_TO_DEVICE);
		if (dma_mapping_error(dev, addr)) {
			spin_lock(&pool_lock);
			pool_pages -= compound_nr(page);
			spin_unlock(&pool_lock);
			pool_account(page, -1);
			__free_pages(page, compound_order(page));
			continue;
		}
		dma_unmap_page_attrs(dev, addr, page_size(page), DMA_TO_DEVICE, DMA_ATTR_SKIP_CPU_SYNC);

		for (i = 0; orders[i] != compound_order(page); i++)
			;
		spin_lock(&pool_lock);
		list_add_tail(&page->lru, &pool_clean[i]);
		spin_unlock(&pool_lock);
	}
}
static DEFINE_KTHREAD_WORK(pool_work, pool_clean_fn);

static unsigned long pool_count(struct shrinker *shrinker, struct shrink_control *sc)
{
	return READ_ONCE(pool_pages) ?: SHRINK_EMPTY;
}

static unsigned long pool_scan(struct shrinker *shrinker, struct shrink_control *sc)
{
	unsigned long freed = 0;
	struct page *page;
	int i;

	while (freed < sc->nr_to_scan) {
		spin_lock(&pool_lock);
		page = list_first_entry_or_null(&pool_dirty, struct page, lru);
		for (i = 0; i < NUM_ORDERS && !page; i++)
			page = list_first_entry_or_null(&pool_clean[i], struct page, lru);
		if (page) {
			list_del(&page->lru);
			pool_pages -= compound_nr(page);
		}
		spin_unlock(&pool_lock);
		if (!page)
			break;
		freed += compound_nr(page);
		pool_account(page, -1);
		__free_pages(page, compound_order(page));
	}
	return freed ?: SHRINK_STOP;
}

/* Without the thread or the shrinker the heap still works, only without the pool. */
static void pool_init(void)
{
	struct shrinker *shrinker;
	int i;

	for (i = 0; i < NUM_ORDERS; i++)
		INIT_LIST_HEAD(&pool_clean[i]);
	shrinker = shrinker_alloc(0, "system-heap-pool");
	if (!shrinker)
		return;
	pool_worker = kthread_create_worker(0, "heap-pool");
	if (IS_ERR(pool_worker)) {
		pool_worker = NULL;
		shrinker_free(shrinker);
		return;
	}
	set_user_nice(pool_worker->task, 10);
	shrinker->count_objects = pool_count;
	shrinker->scan_objects = pool_scan;
	shrinker_register(shrinker);
}

static void system_heap_dma_buf_release(""")
# release: hand the pages of large buffers to the pool
r("""	struct scatterlist *sg;
	int i;

	table = &buffer->sg_table;
	dma_unmap_sgtable(""","""	struct scatterlist *sg;
	bool pool = pool_worker && buffer->len >= SZ_1M;
	int i;

	table = &buffer->sg_table;
	dma_unmap_sgtable(""")
r("""		struct page *page = sg_page(sg);

		__free_pages(page, compound_order(page));
	}
	sg_free_table(table);
	kfree(buffer);
}""","""		struct page *page = sg_page(sg);

		if (!pool || !pool_put(page))
			__free_pages(page, compound_order(page));
	}
	if (pool)
		kthread_queue_work(pool_worker, &pool_work);
	sg_free_table(table);
	kfree(buffer);
}""")
# allocate: pool first, then write back only the pages that did not come from it
r("""		page = alloc_largest_available(size_remaining, max_order);
		if (!page)
			goto free_buffer;
""","""		page = len >= SZ_1M ? pool_take(size_remaining, max_order) : NULL;
		if (!page)
			page = alloc_largest_available(size_remaining, max_order);
		if (!page)
			goto free_buffer;
""")
r("""	ret = dma_map_sgtable(&heap_pdev->dev, table, DMA_BIDIRECTIONAL, 0);
	if (ret)
		goto free_pages;
""","""	ret = dma_map_sgtable(&heap_pdev->dev, table, DMA_BIDIRECTIONAL, DMA_ATTR_SKIP_CPU_SYNC);
	if (ret)
		goto free_pages;
	for_each_sgtable_dma_sg(table, sg, i) {
		page = sg_page(sg);
		if (page_private(page)) {
			set_page_private(page, 0);
			pool_hit += compound_nr(page);
			continue;
		}
		dma_sync_single_for_device(&heap_pdev->dev, sg_dma_address(sg), sg_dma_len(sg), DMA_BIDIRECTIONAL);
		if (len >= SZ_1M)
			pool_miss += compound_nr(page);
	}
""")
r("""		platform_device_unregister(heap_pdev);
		return ret;
	}
""","""		platform_device_unregister(heap_pdev);
		return ret;
	}
	pool_init();
""")
open(sys.argv[2],"w").write(s)
