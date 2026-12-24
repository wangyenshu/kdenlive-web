/* Stubs for System V shared memory, which is unavailable. Callers fall back to other mechanisms. */
#include <errno.h>
#include <stddef.h>
#include <sys/shm.h>
int shmget(key_t key, size_t size, int flags) { (void) key; (void) size; (void) flags; errno = ENOSYS; return -1; }
void *shmat(int id, const void *addr, int flags) { (void) id; (void) addr; (void) flags; errno = ENOSYS; return (void *) -1; }
int shmdt(const void *addr) { (void) addr; errno = ENOSYS; return -1; }
int shmctl(int id, int cmd, struct shmid_ds *buf) { (void) id; (void) cmd; (void) buf; errno = ENOSYS; return -1; }

/* Stubs for extended attributes and futimes, which the in-memory file system does not support */
#include <sys/time.h>
#include <sys/types.h>
ssize_t getxattr(const char *p, const char *n, void *v, size_t s) { (void) p; (void) n; (void) v; (void) s; errno = ENOTSUP; return -1; }
ssize_t fgetxattr(int f, const char *n, void *v, size_t s) { (void) f; (void) n; (void) v; (void) s; errno = ENOTSUP; return -1; }
ssize_t flistxattr(int f, char *l, size_t s) { (void) f; (void) l; (void) s; return 0; }
int fsetxattr(int f, const char *n, const void *v, size_t s, int g) { (void) f; (void) n; (void) v; (void) s; (void) g; errno = ENOTSUP; return -1; }
int futimes(int fd, const struct timeval tv[2]) { (void) fd; (void) tv; return 0; }
