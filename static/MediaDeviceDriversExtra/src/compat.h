/* Newer kernel interfaces that this media source uses and 4.14 lacks */
#include <linux/version.h>
#include <linux/types.h>
#if LINUX_VERSION_CODE < KERNEL_VERSION(4, 16, 0)
typedef unsigned __bitwise __poll_t;
#endif

#if LINUX_VERSION_CODE < KERNEL_VERSION(5, 5, 0)
#include <linux/i2c.h>
#include <linux/err.h>
static inline struct i2c_client *i2c_new_dummy_device(struct i2c_adapter *adapter, u16 address)
{
	struct i2c_client *client = i2c_new_dummy(adapter, address);

	return client ? client : ERR_PTR(-ENODEV);
}

/* NULL (or an ERR_PTR) on failure in 4.14: always an ERR_PTR in the newer form */
static inline struct i2c_client *i2c_new_client_device(struct i2c_adapter *adapter, struct i2c_board_info const *info)
{
	struct i2c_client *client = i2c_new_device(adapter, info);

	return client ? client : ERR_PTR(-ENODEV);
}
#endif

#if LINUX_VERSION_CODE < KERNEL_VERSION(5, 4, 0)
static inline bool i2c_client_has_driver(struct i2c_client *client)
{
	return !IS_ERR_OR_NULL(client) && client->dev.driver;
}
#endif
