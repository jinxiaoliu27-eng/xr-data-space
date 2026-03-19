function createTag(text) {
  const span = document.createElement("span");
  span.className = "tag";
  span.textContent = text;
  return span;
}

function fillHomePage(data) {
  document.getElementById("site-title").textContent = data.site.title;
  document.getElementById("site-description").textContent = data.site.description;
  document.getElementById("article-title").textContent = data.article.title;
  document.getElementById("article-author").textContent = data.article.author;
  document.getElementById("article-affiliation").textContent = data.article.affiliation;
  document.getElementById("article-journal").textContent = data.article.journal;
  document.getElementById("site-updated").textContent = data.site.updatedAt;
  document.getElementById("article-excerpt").textContent = data.article.excerpt;

  const keywordList = document.getElementById("keyword-list");
  data.article.keywords.forEach((keyword) => keywordList.appendChild(createTag(keyword)));

  const catalogList = document.getElementById("catalog-list");
  data.article.sections.forEach((section, index) => {
    const link = document.createElement("a");
    link.className = "catalog__item";
    link.href = `./article.html#${section.id}`;

    const small = document.createElement("small");
    small.textContent = `${String(index + 1).padStart(2, "0")} / ${section.level === 2 ? "一级标题" : "二级标题"}`;

    const strong = document.createElement("strong");
    strong.textContent = section.title;

    const excerpt = document.createElement("span");
    excerpt.textContent = section.paragraphs[0] ? `${section.paragraphs[0].slice(0, 72)}...` : "跳转阅读本节内容";

    link.append(small, strong, excerpt);
    catalogList.appendChild(link);
  });
}

function fillArticlePage(data) {
  document.getElementById("reading-title").textContent = data.article.title;
  document.getElementById("reading-meta").textContent = `${data.article.author} / ${data.article.affiliation} / ${data.article.journal}`;
  document.getElementById("reading-abstract").textContent = data.article.abstract;

  const keywordList = document.getElementById("reading-keywords");
  data.article.keywords.forEach((keyword) => keywordList.appendChild(createTag(keyword)));

  const toc = document.getElementById("reading-toc");
  const body = document.getElementById("reading-body");

  data.article.sections.forEach((section) => {
    const link = document.createElement("a");
    link.className = "toc-link";
    link.dataset.level = String(section.level);
    link.href = `#${section.id}`;

    const linkMeta = document.createElement("small");
    linkMeta.textContent = section.level === 2 ? "Section" : "Subsection";

    const linkTitle = document.createElement("span");
    linkTitle.textContent = section.title;

    link.append(linkMeta, linkTitle);
    toc.appendChild(link);

    const sectionEl = document.createElement("section");
    sectionEl.className = "reading-section";
    sectionEl.id = section.id;

    const heading = document.createElement(section.level === 2 ? "h2" : "h3");
    heading.textContent = section.title;
    sectionEl.appendChild(heading);

    section.paragraphs.forEach((paragraph) => {
      const p = document.createElement("p");
      p.textContent = paragraph;
      sectionEl.appendChild(p);
    });

    body.appendChild(sectionEl);
  });
}

document.addEventListener("DOMContentLoaded", () => {
  const data = window.SITE_DATA;
  if (!data) {
    return;
  }

  const page = document.body.dataset.page;
  if (page === "home") {
    fillHomePage(data);
  } else if (page === "article") {
    fillArticlePage(data);
  }
});
