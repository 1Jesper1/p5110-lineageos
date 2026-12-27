# system_heap.c: flush the CPU cache for graphics buffers only when needed. usage: python3 k612-lazy-sync-patch.py in.c out.c
import sys
s=open(sys.argv[1]).read()
def r(a,b):
    global s
    assert s.count(a)==1,(s.count(a),a[:70]); s=s.replace(a,b)
r("	int vmap_cnt;\n	void *vaddr;\n};","	int vmap_cnt;\n	void *vaddr;\n	int mapped_cnt;		/* device mappings, any device */\n	bool cpu_dirty;		/* CPU may hold lines not yet written back */\n	bool dev_wrote;		/* a device may have written since the last invalidate */\n};")
r("static struct dma_heap *sys_heap;","""static struct dma_heap *sys_heap;

/*
 * Cache maintenance by range is slow on the Cortex-A9 with a PL310 L2 (4 MB per full screen buffer),
 * and it was done at every device map and unmap: 12 % of the busy CPU in an app start. The caches are
 * shared by all importers, so track the state per buffer: write back only what the CPU may have
 * written, invalidate only before the CPU reads what a device may have written.
 * Needs CPU users to use begin/end_cpu_access (DMA_BUF_IOCTL_SYNC). 0 = old behaviour, at run time.
 */
static bool lazy_sync = true;
module_param(lazy_sync, bool, 0644);
static struct platform_device *heap_pdev;""")
r("""	struct sg_table *table = a->table;
	int ret;

	ret = dma_map_sgtable(attachment->dev, table, direction, 0);
	if (ret)
		return ERR_PTR(ret);

	a->mapped = true;
	return table;""","""	struct system_heap_buffer *buffer = attachment->dmabuf->priv;
	struct sg_table *table = a->table;
	unsigned long attrs = 0;
	int ret;

	mutex_lock(&buffer->lock);
	if (lazy_sync && !buffer->cpu_dirty)
		attrs = DMA_ATTR_SKIP_CPU_SYNC;
	ret = dma_map_sgtable(attachment->dev, table, direction, attrs);
	if (!ret) {
		a->mapped = true;
		buffer->mapped_cnt++;
		buffer->cpu_dirty = false;
		if (direction != DMA_TO_DEVICE)
			buffer->dev_wrote = true;
	}
	mutex_unlock(&buffer->lock);
	return ret ? ERR_PTR(ret) : table;""")
r("""	a->mapped = false;
	dma_unmap_sgtable(attachment->dev, table, direction, 0);""","""	struct system_heap_buffer *buffer = attachment->dmabuf->priv;

	mutex_lock(&buffer->lock);
	a->mapped = false;
	buffer->mapped_cnt--;
	dma_unmap_sgtable(attachment->dev, table, direction, lazy_sync ? DMA_ATTR_SKIP_CPU_SYNC : 0);
	mutex_unlock(&buffer->lock);""")
r("""		invalidate_kernel_vmap_range(buffer->vaddr, buffer->len);
""","""		invalidate_kernel_vmap_range(buffer->vaddr, buffer->len);
	if (lazy_sync) {
		if (buffer->dev_wrote) {
			/* never drop lines the CPU wrote */
			if (buffer->cpu_dirty)
				dma_sync_sgtable_for_device(&heap_pdev->dev, &buffer->sg_table, DMA_TO_DEVICE);
			buffer->cpu_dirty = false;
			dma_sync_sgtable_for_cpu(&heap_pdev->dev, &buffer->sg_table, DMA_FROM_DEVICE);
			buffer->dev_wrote = buffer->mapped_cnt > 0;
		}
		if (direction != DMA_FROM_DEVICE)
			buffer->cpu_dirty = true;
		mutex_unlock(&buffer->lock);
		return 0;
	}
	if (direction != DMA_FROM_DEVICE)
		buffer->cpu_dirty = true;
""")
r("""		flush_kernel_vmap_range(buffer->vaddr, buffer->len);
""","""		flush_kernel_vmap_range(buffer->vaddr, buffer->len);
	if (direction != DMA_FROM_DEVICE)
		buffer->cpu_dirty = true;
	if (lazy_sync) {
		/* no device mapping: the next map writes back */
		if (buffer->cpu_dirty && buffer->mapped_cnt) {
			dma_sync_sgtable_for_device(&heap_pdev->dev, &buffer->sg_table, DMA_TO_DEVICE);
			buffer->cpu_dirty = false;
		}
		mutex_unlock(&buffer->lock);
		return 0;
	}
""")
r("""	table = &buffer->sg_table;
	for_each_sgtable_sg(table, sg, i) {
		struct page *page""","""	table = &buffer->sg_table;
	dma_unmap_sgtable(&heap_pdev->dev, table, DMA_BIDIRECTIONAL, DMA_ATTR_SKIP_CPU_SYNC);
	for_each_sgtable_sg(table, sg, i) {
		struct page *page""")
r("""	exp_info.exp_name = dma_heap_get_name(heap);""","""	/* writes back the zeroed pages once and sets the addresses used by the syncs above */
	ret = dma_map_sgtable(&heap_pdev->dev, table, DMA_BIDIRECTIONAL, 0);
	if (ret)
		goto free_pages;

	exp_info.exp_name = dma_heap_get_name(heap);""")
r("""		ret = PTR_ERR(dmabuf);
		goto free_pages;""","""		ret = PTR_ERR(dmabuf);
		dma_unmap_sgtable(&heap_pdev->dev, table, DMA_BIDIRECTIONAL, DMA_ATTR_SKIP_CPU_SYNC);
		goto free_pages;""")
i=s.index("static int system_heap_create(void)"); j=s.index("{",i); k=s.index("exp_info.name",j)
s=s[:k]+"""heap_pdev = platform_device_register_simple("system-heap", PLATFORM_DEVID_NONE, NULL, 0);
	if (IS_ERR(heap_pdev))
		return PTR_ERR(heap_pdev);
	ret = dma_coerce_mask_and_coherent(&heap_pdev->dev, DMA_BIT_MASK(32));
	if (ret) {
		platform_device_unregister(heap_pdev);
		return ret;
	}

	"""+s[k:]
s=s[:j]+s[j:].replace("struct dma_heap_export_info exp_info;","struct dma_heap_export_info exp_info;\n	int ret;",1)
r("#include <linux/module.h>\n","#include <linux/module.h>\n#include <linux/platform_device.h>\n")
open(sys.argv[2],'w').write(s)
