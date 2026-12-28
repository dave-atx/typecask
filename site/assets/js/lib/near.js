// Calls back once for each element as it comes near the viewport.
export const near = (elements, callback, margin = "600px 0px") => {
  const observer = new IntersectionObserver(
    (seen) => {
      for (const { isIntersecting, target } of seen) {
        if (!isIntersecting) continue;
        observer.unobserve(target);
        callback(target);
      }
    },
    { rootMargin: margin },
  );
  for (const element of elements) observer.observe(element);
};
