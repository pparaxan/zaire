(function() {
    const CAT_namespace = 0;
    const CAT_container = 1;
    const CAT_global_variable = 2;
    const CAT_function = 3;
    const CAT_primitive = 4;
    const CAT_error_set = 5;
    const CAT_global_const = 6;
    const CAT_alias = 7;
    const CAT_type = 8;
    const CAT_type_type = 9;
    const CAT_type_function = 10;

    const LOG_err = 0;
    const LOG_warn = 1;
    const LOG_info = 2;
    const LOG_debug = 3;

    const domDocTestsCode = document.getElementById("docTestsCode");
    const domFnErrorsAnyError = document.getElementById("fnErrorsAnyError");
    const domFnProto = document.getElementById("fnProto");
    const domFnProtoCode = document.getElementById("fnProtoCode");
    const domListErrSets = document.getElementById("listErrSets");
    const domListFields = document.getElementById("listFields");
    const domListParams = document.getElementById("listParams");
    const domListFnErrors = document.getElementById("listFnErrors");
    const domListFns = document.getElementById("listFns");
    const domListGlobalVars = document.getElementById("listGlobalVars");
    const domListNamespaces = document.getElementById("listNamespaces");
    const domListNav = document.getElementById("listNav");
    const domListSearchResults = document.getElementById("listSearchResults");
    const domListTypes = document.getElementById("listTypes");
    const domListValues = document.getElementById("listValues");
    const domSearch = document.getElementById("search");
    const domSearchPanel = document.getElementById("searchPanel");
    const domSearchToggle = document.getElementById("searchToggle");
    const domSourceLink = document.getElementById("sourceLink");
    const domSectDocTests = document.getElementById("sectDocTests");
    const domSectErrSets = document.getElementById("sectErrSets");
    const domSectFields = document.getElementById("sectFields");
    const domSectParams = document.getElementById("sectParams");
    const domSectFnErrors = document.getElementById("sectFnErrors");
    const domSectFns = document.getElementById("sectFns");
    const domSectGlobalVars = document.getElementById("sectGlobalVars");
    const domSectNamespaces = document.getElementById("sectNamespaces");
    const domSectNav = document.getElementById("sectNav");
    const domSectSearchNoResults = document.getElementById("sectSearchNoResults");
    const domSectSearchResults = document.getElementById("sectSearchResults");
    const domSectSource = document.getElementById("sectSource");
    const domSectTypes = document.getElementById("sectTypes");
    const domSectValues = document.getElementById("sectValues");
    const domSourceText = document.getElementById("sourceText");
    const domSourceLineNumbers = document.getElementById("sourceLineNumbers");
    const domStatus = document.getElementById("status");
    const domTableFnErrors = document.getElementById("tableFnErrors");
    const domTldDocs = document.getElementById("tldDocs");
    const domErrors = document.getElementById("errors");
    const domErrorsText = document.getElementById("errorsText");

    if (location.protocol !== "http:" && location.protocol !== "https:") {
        domStatus.textContent = "Serve this documentation over HTTP(S) to view it.";
        return;
    }

    var searchTimer = null;
    var isSearchOpen = false;
    var rootModuleSummary = "";
    const siteTitle = document
        .querySelector('meta[name="zaire-title"]')
        ?.getAttribute("content") || "Zaire Documentation";

    const curNav = {
        // 0 = home
        // 1 = decl (decl)
        // 2 = source (path)
        // 3 = file documentation (both path and [root] decl)
        tag: 0,
        // unsigned int: decl index
        decl: null,
        // string file name matching tarball path
        path: null,

        // when this is populated, pressing the "view source" command will
        // navigate to this hash.
        viewSourceHash: null,
    };
    var curNavSearch = "";
    var curSearchIndex = -1;
    var imFeelingLucky = false;

    // names of modules in the same order as wasm
    const moduleList = [];
    const moduleRoots = new Map();
    const linkTargets = new Map();

    var wasm_exports = null;

    const text_decoder = new TextDecoder();
    const text_encoder = new TextEncoder();

    async function loadAssets() {
        return Promise.all(["main.wasm", "sources.tar"].map(async function(path) {
            const response = await fetch(path);
            if (!response.ok) throw new Error("Unable to download " + path + " (HTTP " + response.status + ")");
            return response.arrayBuffer();
        }));
    }

    loadAssets().then(async function([wasmBytes, sources]) {
        // Byte instantiation also supports hosts that omit the application/wasm MIME type.
        const obj = await WebAssembly.instantiate(wasmBytes, {
            js: {
                log: function(level, ptr, len) {
                    const msg = decodeString(ptr, len);
                    switch (level) {
                        case LOG_err:
                            console.error(msg);
                            domErrorsText.textContent += msg + "\n";
                            domErrors.classList.remove("hidden");
                            break;
                        case LOG_warn:
                            console.warn(msg);
                            break;
                        case LOG_info:
                            console.info(msg);
                            break;
                        case LOG_debug:
                            console.debug(msg);
                            break;
                    }
                },
            },
        });
        wasm_exports = obj.instance.exports;
        window.wasm = obj; // for debugging

        const js_array = new Uint8Array(sources);
        const ptr = wasm_exports.alloc(js_array.length);
        const wasm_array = new Uint8Array(wasm_exports.memory.buffer, ptr, js_array.length);
        wasm_array.set(js_array);
        wasm_exports.unpack(ptr, js_array.length);

        updateModuleList();
        for (let index = 0; index < moduleList.length; index++) moduleRootDecl(index);
        rootModuleSummary = getRootModuleSummary();

        window.addEventListener('popstate', onPopState, false);
        domSearch.addEventListener('keydown', onSearchKeyDown, false);
        domSearch.addEventListener('input', onSearchChange, false);
        domSearchToggle.addEventListener('click', onSearchToggleClick, false);
        window.addEventListener('keydown', onWindowKeyDown, false);
        onHashChange(null);
        if (domSearch.value) {
            // user started typing a search query while the page was loading
            curSearchIndex = -1;
            isSearchOpen = true;
            syncSearchVisibility();
            startAsyncSearch();
        }
    }).catch(function(error) {
        domStatus.textContent = "Unable to load documentation: " + error.message;
        domStatus.classList.remove("hidden");
        console.error(error);
    });

    function renderTitle() {
        const suffix = " - " + siteTitle;
        if (curNavSearch.length > 0) {
            document.title = curNavSearch + " - Search" + suffix;
        } else if (curNav.decl != null) {
            document.title = fullyQualifiedName(curNav.decl) + suffix;
        } else if (curNav.path != null) {
            document.title = curNav.path + suffix;
        } else {
            document.title = moduleList[0] + suffix; // Home
        }
    }

    function render() {
        renderContent();
        validateInternalLinks();
        updateSidebar();
    }

    function validateInternalLinks() {
        for (const link of document.querySelectorAll('.page-content a[href^="#"], .page-content a[data-unresolved-target]')) {
            const href = link.getAttribute("href") || link.dataset.unresolvedTarget;
            if (!linkTargets.has(href)) {
                let available = false;
                try {
                    const target = decodeURIComponent(href.slice(1).split("?")[0]);
                    if (!target || document.getElementById(target)) available = true;
                    else if (target.startsWith("src/")) available = findFileRoot(target.slice(4)) != null;
                    else if (target.startsWith("file/")) available = findFileRoot(target.slice(5)) != null;
                    else available = findDecl(target) != null;
                } catch {
                    available = false;
                }
                linkTargets.set(href, available);
            }
            if (linkTargets.get(href)) {
                link.setAttribute("href", href);
                link.removeAttribute("aria-disabled");
                delete link.dataset.unresolvedTarget;
            } else {
                link.dataset.unresolvedTarget = href;
                link.removeAttribute("href");
                link.setAttribute("aria-disabled", "true");
            }
        }
    }

    function updateSidebar() {
        const sections = [domSectParams, domSectFnErrors, domSectFields,
            domSectTypes, domSectNamespaces, domSectGlobalVars, domSectValues,
            domSectFns, domSectErrSets, domSectDocTests, domSectSource];
        const links = document.getElementById("sectionLinks");
        links.replaceChildren();
        for (const section of sections) {
            if (section.classList.contains("hidden")) continue;
            const button = document.createElement("button");
            button.type = "button";
            button.textContent = section.querySelector("h2").textContent;
            button.addEventListener("click", function() {
                section.scrollIntoView({ block: "start" });
                section.setAttribute("tabindex", "-1");
                section.focus({ preventScroll: true });
            });
            links.appendChild(button);
        }
        document.getElementById("itemNavigation").classList.toggle("hidden", !links.children.length);
        const activePath = curNav.path || (curNav.decl != null
            ? unwrapString(wasm_exports.decl_file_path(curNav.decl)) : "");
        for (const link of document.querySelectorAll("#projectFiles a")) {
            if (link.dataset.path === activePath) {
                link.setAttribute("aria-current", "page");
                let parent = link.parentElement;
                while (parent && parent.id !== "projectFiles") {
                    if (parent.tagName === "DETAILS") parent.open = true;
                    parent = parent.parentElement;
                }
            } else link.removeAttribute("aria-current");
        }
    }

    function renderContent() {
        document.getElementById("homeTitle").classList.add("hidden");
        domFnErrorsAnyError.classList.add("hidden");
        domFnProto.classList.add("hidden");
        domSectErrSets.classList.add("hidden");
        domSectDocTests.classList.add("hidden");
        domSectFields.classList.add("hidden");
        domSectParams.classList.add("hidden");
        domSectFnErrors.classList.add("hidden");
        domSectFns.classList.add("hidden");
        domSectGlobalVars.classList.add("hidden");
        domSectNamespaces.classList.add("hidden");
        domSectNav.classList.add("hidden");
        domSectSearchNoResults.classList.add("hidden");
        domSectSearchResults.classList.add("hidden");
        domSectSource.classList.add("hidden");
        domSectTypes.classList.add("hidden");
        domSectValues.classList.add("hidden");
        domStatus.classList.add("hidden");
        domTableFnErrors.classList.add("hidden");
        domTldDocs.classList.add("hidden");
        curNav.viewSourceHash = null;

        renderTitle();

        if (curNavSearch !== "") {
            renderSearch();
            syncSourceLink();
            return;
        }

        switch (curNav.tag) {
            case 0:
                renderHome();
                break;
            case 1:
                if (curNav.decl == null) {
                    renderNotFound();
                } else {
                    renderDecl(curNav.decl);
                }
                break;
            case 2:
                return renderSource(curNav.path);
            case 3:
                if (curNav.decl == null) renderNotFound();
                else renderDecl(curNav.decl);
                break;
            default:
                throw new Error("invalid navigation state");
        }

        syncSourceLink();
    }

    function renderHome() {
        if (moduleList.length == 0) {
            domStatus.textContent = "sources.tar contains no modules";
            domStatus.classList.remove("hidden");
            return;
        }
        renderModule(0);
        domSectNav.classList.add("hidden");
        const heading = document.getElementById("homeTitle");
        heading.textContent = rootModuleSummary || siteTitle;
        heading.classList.remove("hidden");
        const first = domTldDocs.querySelector("p");
        if (first && normalizeWhitespace(first.textContent) === rootModuleSummary) first.remove();
    }

    function renderModule(pkg_index) {
        const root_decl = moduleRootDecl(pkg_index);
        return renderDecl(root_decl);
    }

    function renderDecl(decl_index) {
        const category = wasm_exports.categorize_decl(decl_index, 0);
        switch (category) {
            case CAT_namespace:
            case CAT_container:
                return renderNamespacePage(decl_index);
            case CAT_global_variable:
            case CAT_primitive:
            case CAT_global_const:
            case CAT_type:
            case CAT_type_type:
                return renderGlobal(decl_index);
            case CAT_function:
                return renderFunction(decl_index);
            case CAT_type_function:
                return renderTypeFunction(decl_index);
            case CAT_error_set:
                return renderErrorSetPage(decl_index);
            case CAT_alias:
                return renderDecl(wasm_exports.get_aliasee());
            default:
                throw new Error("unrecognized category " + category);
        }
    }

    function renderSource(path) {
        const decl_index = findFileRoot(path);
        if (decl_index == null) return renderNotFound();
        curNav.viewSourceHash = location.hash;

        renderNavFancy(decl_index, [{
            name: "[src]",
            href: location.hash,
            sourceMarker: true,
        }]);

        domSourceLineNumbers.innerHTML = declLineNumbersHtml(decl_index);
        domSourceText.innerHTML = declSourceHtml(decl_index);

        domSectSource.classList.remove("hidden");
        syncSourceLink();
    }

    function renderDeclHeading(decl_index) {
        curNav.viewSourceHash = "#src/" + unwrapString(wasm_exports.decl_file_path(decl_index));

        renderTopLevelDocs(decl_index);
    }

    function renderTopLevelDocs(decl_index) {
        const tld_docs_html = cleanDocHtml(unwrapString(wasm_exports.decl_docs_html(decl_index, false)));
        if (tld_docs_html.length > 0) {
            domTldDocs.innerHTML = tld_docs_html;
            domTldDocs.classList.remove("hidden");
        }
    }

    function syncSourceLink() {
        const hasSourceLink = curNav.tag !== 0 && curNav.viewSourceHash != null;
        domSourceLink.classList.toggle("hidden", !hasSourceLink);
        if (hasSourceLink) {
            domSourceLink.setAttribute("href", curNav.viewSourceHash);
        }
    }

    function renderNav(cur_nav_decl) {
        return renderNavFancy(cur_nav_decl, []);
    }

    function renderNavFancy(cur_nav_decl, list) {
        {
            // First, walk backwards the decl parents within a file.
            let decl_it = cur_nav_decl;
            let prev_decl_it = null;
            while (decl_it != null) {
                const moduleIndex = moduleList.findIndex((_, index) =>
                    moduleRootDecl(index) === decl_it);
                list.push({
                    name: moduleIndex < 0 ? declIndexName(decl_it) : moduleList[moduleIndex],
                    href: navLinkDeclIndex(decl_it),
                });
                prev_decl_it = decl_it;
                decl_it = declParent(decl_it);
            }

            // Next, walk backwards the file path segments.
            if (prev_decl_it != null) {
                const file_path = fullyQualifiedName(prev_decl_it);
                const parts = file_path.split(".");
                parts.pop(); // skip last
                for (;;) {
                    const href = navLinkFqn(parts.join("."));
                    const part = parts.pop();
                    if (!part) break;
                    list.push({
                        name: part,
                        href: href,
                    });
                }
            }

            list.reverse();
        }
        resizeDomList(domListNav, list.length, '<li><a href="#"></a></li>');

        for (let i = 0; i < list.length; i += 1) {
            const liDom = domListNav.children[i];
            const aDom = liDom.children[0];
            liDom.classList.toggle("source-marker", list[i].sourceMarker === true);
            aDom.textContent = list[i].name;
            aDom.setAttribute('href', list[i].href);
            if (i + 1 == list.length) {
                aDom.classList.add("active");
            } else {
                aDom.classList.remove("active");
            }
        }

        domSectNav.classList.remove("hidden");
    }

    function renderNotFound() {
        domStatus.textContent = "Declaration not found.";
        domStatus.classList.remove("hidden");
    }

    function navLinkFqn(full_name) {
        return '#' + full_name;
    }

    function navLinkDeclIndex(decl_index) {
        return navLinkFqn(fullyQualifiedName(decl_index));
    }

    function resizeDomList(listDom, desiredLen, templateHtml) {
        const missing = desiredLen - listDom.childElementCount;
        if (missing > 0) {
            // Parse once and attach new rows together, including multi-element rows.
            const template = document.createElement("template");
            template.innerHTML = templateHtml;
            const fragment = document.createDocumentFragment();
            for (let i = 0; i < missing; i += 1) {
                fragment.append(template.content.cloneNode(true));
            }
            listDom.append(fragment);
        }
        while (desiredLen < listDom.childElementCount) {
            listDom.lastElementChild.remove();
        }
    }

    function renderErrorSetPage(decl_index) {
        renderNav(decl_index);
        renderDeclHeading(decl_index);

        const errorSetList = declErrorSet(decl_index).slice();
        renderErrorSet(decl_index, errorSetList);
    }

    function renderErrorSet(base_decl, errorSetList) {
        if (errorSetList != null && errorSetList.length === 0) return;
        if (errorSetList == null) {
            domFnErrorsAnyError.classList.remove("hidden");
        } else {
            resizeDomList(domListFnErrors, errorSetList.length, '<div></div>');
            for (let i = 0; i < errorSetList.length; i += 1) {
                const divDom = domListFnErrors.children[i];
                const html = unwrapString(wasm_exports.error_html(base_decl, errorSetList[i]));
                divDom.innerHTML = html;
            }
            domTableFnErrors.classList.remove("hidden");
        }
        domSectFnErrors.classList.remove("hidden");
    }

    function renderParams(decl_index) {
        // Prevent params from being emptied next time wasm calls memory.grow.
        const params = declParams(decl_index).slice();
        if (params.length !== 0) {
            resizeDomList(domListParams, params.length, '<div></div>');
            for (let i = 0; i < params.length; i += 1) {
                const divDom = domListParams.children[i];
                divDom.innerHTML = cleanDocHtml(unwrapString(wasm_exports.decl_param_html(decl_index, params[i])));
            }
            domSectParams.classList.remove("hidden");
        }
    }

    function renderTypeFunction(decl_index) {
        renderNav(decl_index);
        renderDeclHeading(decl_index);
        renderTopLevelDocs(decl_index);
        renderParams(decl_index);
        renderDocTests(decl_index);

        const members = unwrapSlice32(wasm_exports.type_fn_members(decl_index, false)).slice();
        const fields = unwrapSlice32(wasm_exports.type_fn_fields(decl_index)).slice();
        if (members.length !== 0 || fields.length !== 0) {
            renderNamespace(decl_index, members, fields);
        } else {
            domSourceLineNumbers.innerHTML = declLineNumbersHtml(decl_index);
            domSourceText.innerHTML = declSourceHtml(decl_index);
            domSectSource.classList.remove("hidden");
        }
    }

    function renderDocTests(decl_index) {
        const doctest_html = declDoctestHtml(decl_index);
        if (doctest_html.length > 0) {
            domDocTestsCode.innerHTML = doctest_html;
            domSectDocTests.classList.remove("hidden");
        }
    }

    function renderFunction(decl_index) {
        renderNav(decl_index);
        renderDeclHeading(decl_index);
        renderTopLevelDocs(decl_index);
        renderParams(decl_index);
        renderDocTests(decl_index);

        domFnProtoCode.innerHTML = fnProtoHtml(decl_index, false);
        domFnProto.classList.remove("hidden");


        const errorSetNode = fnErrorSet(decl_index);
        if (errorSetNode != null) {
            const base_decl = wasm_exports.fn_error_set_decl(decl_index, errorSetNode);
            renderErrorSet(base_decl, errorSetNodeList(decl_index, errorSetNode));
        }

        domSourceLineNumbers.innerHTML = declLineNumbersHtml(decl_index);
        domSourceText.innerHTML = declSourceHtml(decl_index);
        domSectSource.classList.remove("hidden");
    }

    function renderGlobal(decl_index) {
        renderNav(decl_index);
        renderDeclHeading(decl_index);

        const docs_html = declDocsHtmlShort(decl_index);
        if (docs_html.length > 0) {
            domTldDocs.innerHTML = docs_html;
            domTldDocs.classList.remove("hidden");
        }

        domSourceLineNumbers.innerHTML = declLineNumbersHtml(decl_index);
        domSourceText.innerHTML = declSourceHtml(decl_index);
        domSectSource.classList.remove("hidden");
    }

    function renderNamespace(base_decl, members, fields) {
        const typesList = [];
        const namespacesList = [];
        const errSetsList = [];
        const fnsList = [];
        const varsList = [];
        const valsList = [];

        member_loop: for (let i = 0; i < members.length; i += 1) {
            let member = members[i];
            const original = member;
            while (true) {
                const member_category = wasm_exports.categorize_decl(member, 0);
                switch (member_category) {
                    case CAT_namespace:
                        namespacesList.push({
                            original: original,
                            member: member
                        });
                        continue member_loop;
                    case CAT_container:
                        typesList.push({
                            original: original,
                            member: member
                        });
                        continue member_loop;
                    case CAT_global_variable:
                        varsList.push(member);
                        continue member_loop;
                    case CAT_function:
                        fnsList.push(member);
                        continue member_loop;
                    case CAT_type:
                    case CAT_type_type:
                    case CAT_type_function:
                        typesList.push({
                            original: original,
                            member: member
                        });
                        continue member_loop;
                    case CAT_error_set:
                        errSetsList.push({
                            original: original,
                            member: member
                        });
                        continue member_loop;
                    case CAT_global_const:
                    case CAT_primitive:
                        valsList.push({
                            original: original,
                            member: member
                        });
                        continue member_loop;
                    case CAT_alias:
                        member = wasm_exports.get_aliasee();
                        continue;
                    default:
                        throw new Error("uknown category: " + member_category);
                }
            }
        }

        typesList.sort(byDeclIndexName2);
        namespacesList.sort(byDeclIndexName2);
        errSetsList.sort(byDeclIndexName2);
        fnsList.sort(byDeclIndexName);
        varsList.sort(byDeclIndexName);
        valsList.sort(byDeclIndexName2);

        renderDeclarationList(domListTypes, domSectTypes, typesList);
        renderDeclarationList(domListNamespaces, domSectNamespaces, namespacesList);
        renderDeclarationList(domListErrSets, domSectErrSets, errSetsList);

        if (fnsList.length !== 0) {
            resizeDomList(domListFns, fnsList.length,
                '<div><dt><code></code></dt><dd></dd></div>');
            for (let i = 0; i < fnsList.length; i += 1) {
                const decl = fnsList[i];
                const divDom = domListFns.children[i];

                const dtDom = divDom.children[0];
                const ddDocs = divDom.children[1];
                const protoCodeDom = dtDom.children[0];

                protoCodeDom.innerHTML = fnProtoHtml(decl, true);
                ddDocs.innerHTML = declDocsHtmlShort(decl);
            }
            domSectFns.classList.remove("hidden");
        }

        if (fields.length !== 0) {
            resizeDomList(domListFields, fields.length, '<div></div>');
            for (let i = 0; i < fields.length; i += 1) {
                const divDom = domListFields.children[i];
                divDom.innerHTML = cleanDocHtml(unwrapString(wasm_exports.decl_field_html(base_decl, fields[i])));
            }
            domSectFields.classList.remove("hidden");
        }

        if (varsList.length !== 0) {
            resizeDomList(domListGlobalVars, varsList.length,
                '<tr><td><a href="#"></a></td><td></td><td></td></tr>');
            for (let i = 0; i < varsList.length; i += 1) {
                const decl = varsList[i];
                const trDom = domListGlobalVars.children[i];

                const tdName = trDom.children[0];
                const tdNameA = tdName.children[0];
                const tdType = trDom.children[1];
                const tdDesc = trDom.children[2];

                tdNameA.setAttribute('href', navLinkDeclIndex(decl));
                tdNameA.textContent = declIndexName(decl);

                tdType.innerHTML = declTypeHtml(decl);
                tdDesc.innerHTML = declDocsHtmlShort(decl);
            }
            domSectGlobalVars.classList.remove("hidden");
        }

        if (valsList.length !== 0) {
            resizeDomList(domListValues, valsList.length,
                '<tr><td><a href="#"></a></td><td></td><td></td></tr>');
            for (let i = 0; i < valsList.length; i += 1) {
                const trDom = domListValues.children[i];
                const tdName = trDom.children[0];
                const tdNameA = tdName.children[0];
                const tdType = trDom.children[1];
                const tdDesc = trDom.children[2];

                const original_decl = valsList[i].original;
                const decl = valsList[i].member;
                tdNameA.setAttribute('href', navLinkDeclIndex(decl));
                tdNameA.textContent = declIndexName(original_decl);

                tdType.innerHTML = declTypeHtml(decl);
                tdDesc.innerHTML = declDocsHtmlShort(decl);
            }
            domSectValues.classList.remove("hidden");
        }
    }

    function renderDeclarationList(list, section, declarations) {
        if (declarations.length === 0) return;
        resizeDomList(list, declarations.length, '<li><a href="#"></a><div></div></li>');
        for (let i = 0; i < declarations.length; i += 1) {
            const { original, member } = declarations[i];
            const row = list.children[i];
            row.children[0].textContent = declIndexName(original);
            row.children[0].setAttribute("href", navLinkDeclIndex(member));
            row.children[1].innerHTML = declDocsHtmlShort(member);
        }
        section.classList.remove("hidden");
    }

    function renderNamespacePage(decl_index) {
        renderNav(decl_index);
        renderDeclHeading(decl_index);
        const members = namespaceMembers(decl_index, false).slice();
        const fields = declFields(decl_index).slice();
        renderNamespace(decl_index, members, fields);
    }

    function operatorCompare(a, b) {
        if (a === b) {
            return 0;
        } else if (a < b) {
            return -1;
        } else {
            return 1;
        }
    }

    function updateCurNav(location_hash) {
        curNav.tag = 0;
        curNav.decl = null;
        curNav.path = null;
        curNav.viewSourceHash = null;
        curNavSearch = "";

        if (location_hash.length > 1 && location_hash[0] === '#') {
            const query = location_hash.substring(1);
            const qpos = query.indexOf("?");
            let nonSearchPart;
            if (qpos === -1) {
                nonSearchPart = query;
            } else {
                nonSearchPart = query.substring(0, qpos);
                curNavSearch = decodeURIComponent(query.substring(qpos + 1));
            }

            if (nonSearchPart.length > 0) {
                const source_mode = nonSearchPart.startsWith("src/");
                if (source_mode) {
                    curNav.tag = 2;
                    curNav.path = nonSearchPart.substring(4);
                } else if (nonSearchPart.startsWith("file/")) {
                    curNav.tag = 3;
                    curNav.path = nonSearchPart.substring(5);
                    curNav.decl = findFileRoot(curNav.path);
                } else {
                    curNav.tag = 1;
                    curNav.decl = findDecl(nonSearchPart);
                }
            }
        }
    }

    function onHashChange(state) {
        // Use a non-null state value to prevent the window scrolling if the user goes back to this history entry.
        history.replaceState({}, "");
        navigate(location.hash);
        if (state == null) window.scrollTo({
            top: 0
        });
    }

    function onPopState(ev) {
        onHashChange(ev.state);
        syncDomSearch();
    }

    function navigate(location_hash) {
        updateCurNav(location_hash);
        syncDomSearch();
        render();
        syncSearchVisibility();
        if (imFeelingLucky) {
            imFeelingLucky = false;
            activateSelectedResult();
        }
    }

    function syncDomSearch() {
        if (domSearch.value !== curNavSearch) {
            domSearch.value = curNavSearch;
        }
    }

    function syncSearchVisibility(options) {
        const visible = isSearchOpen || curNavSearch !== "";
        domSearchPanel.classList.toggle("hidden", !visible);
        domSearchToggle.classList.toggle("active", visible);
        domSearchToggle.setAttribute("aria-expanded", visible ? "true" : "false");

        if (visible && options?.focus) {
            domSearch.focus();
            if (options.select) {
                domSearch.select();
            }
        } else if (!visible && options?.clearFocus) {
            domSearch.blur();
        }

        if (visible && options?.search) {
            startAsyncSearch();
        }
    }

    function setSearchOpen(open, options) {
        isSearchOpen = open;
        syncSearchVisibility(options);
    }

    function onSearchToggleClick() {
        setSearchOpen(!isSearchOpen, {
            focus: !isSearchOpen,
            select: !isSearchOpen,
            search: !isSearchOpen,
            clearFocus: isSearchOpen,
        });
    }

    function activateSelectedResult() {
        if (domSectSearchResults.classList.contains("hidden")) {
            return;
        }

        var liDom = domListSearchResults.children[curSearchIndex];
        if (liDom == null && domListSearchResults.children.length !== 0) {
            liDom = domListSearchResults.children[0];
        }
        if (liDom != null) {
            var aDom = liDom.children[0];
            location.href = aDom.getAttribute("href");
            curSearchIndex = -1;
        }
        domSearch.blur();
    }

    function onSearchKeyDown(ev) {
        switch (ev.code) {
            case "Enter":
                if (ev.shiftKey || ev.ctrlKey || ev.altKey) return;

                clearAsyncSearch();
                imFeelingLucky = true;
                location.hash = computeSearchHash();

                ev.preventDefault();
                ev.stopPropagation();
                return;
            case "Escape":
                if (ev.shiftKey || ev.ctrlKey || ev.altKey) return;

                domSearch.value = "";
                curSearchIndex = -1;
                ev.preventDefault();
                ev.stopPropagation();
                setSearchOpen(false, {
                    clearFocus: true
                });
                startSearch();
                return;
            case "ArrowUp":
                if (ev.shiftKey || ev.ctrlKey || ev.altKey) return;

                moveSearchCursor(-1);
                ev.preventDefault();
                ev.stopPropagation();
                return;
            case "ArrowDown":
                if (ev.shiftKey || ev.ctrlKey || ev.altKey) return;

                moveSearchCursor(1);
                ev.preventDefault();
                ev.stopPropagation();
                return;
            default:
                ev.stopPropagation(); // prevent keyboard shortcuts
                return;
        }
    }

    function onSearchChange() {
        curSearchIndex = -1;
        startAsyncSearch();
    }

    function moveSearchCursor(dir) {
        if (curSearchIndex < 0 || curSearchIndex >= domListSearchResults.children.length) {
            if (dir > 0) {
                curSearchIndex = -1 + dir;
            } else if (dir < 0) {
                curSearchIndex = domListSearchResults.children.length + dir;
            }
        } else {
            curSearchIndex += dir;
        }
        if (curSearchIndex < 0) {
            curSearchIndex = 0;
        }
        if (curSearchIndex >= domListSearchResults.children.length) {
            curSearchIndex = domListSearchResults.children.length - 1;
        }
        renderSearchCursor();
    }

    function onWindowKeyDown(ev) {
        switch (ev.code) {
            case "Escape":
                if (ev.shiftKey || ev.ctrlKey || ev.altKey) return;
                if (isSearchOpen && curNavSearch === "") {
                    setSearchOpen(false, {
                        clearFocus: true
                    });
                    ev.preventDefault();
                    ev.stopPropagation();
                }
                break;
            case "KeyS":
                if (ev.shiftKey || ev.ctrlKey || ev.altKey) return;
                setSearchOpen(true, {
                    focus: true,
                    select: true,
                    search: true
                });
                ev.preventDefault();
                ev.stopPropagation();
                break;
            case "KeyU":
                if (ev.shiftKey || ev.ctrlKey || ev.altKey) return;
                ev.preventDefault();
                ev.stopPropagation();
                navigateToSource();
                break;
        }
    }

    function navigateToSource() {
        if (curNav.viewSourceHash != null) {
            location.hash = curNav.viewSourceHash;
        }
    }

    function clearAsyncSearch() {
        if (searchTimer != null) {
            clearTimeout(searchTimer);
            searchTimer = null;
        }
    }

    function startAsyncSearch() {
        clearAsyncSearch();
        searchTimer = setTimeout(startSearch, 100);
    }

    function computeSearchHash() {
        // How location.hash works:
        // 1. http://example.com/     => ""
        // 2. http://example.com/#    => ""
        // 3. http://example.com/#foo => "#foo"
        // wat
        const oldWatHash = location.hash;
        const oldHash = oldWatHash.startsWith("#") ? oldWatHash : "#" + oldWatHash;
        const parts = oldHash.split("?");
        const newPart2 = (domSearch.value === "") ? "" : ("?" + domSearch.value);
        return parts[0] + newPart2;
    }

    function startSearch() {
        clearAsyncSearch();
        navigate(computeSearchHash());
    }

    function renderSearch() {
        renderNav(curNav.decl);

        const ignoreCase = (curNavSearch.toLowerCase() === curNavSearch);
        const results = executeQuery(curNavSearch, ignoreCase);

        if (results.length !== 0) {
            resizeDomList(domListSearchResults, results.length, '<li><a href="#"></a></li>');

            for (let i = 0; i < results.length; i += 1) {
                const liDom = domListSearchResults.children[i];
                const aDom = liDom.children[0];
                const match = results[i];
                const full_name = fullyQualifiedName(match);
                aDom.textContent = full_name;
                aDom.setAttribute('href', navLinkFqn(full_name));
            }
            renderSearchCursor();

            domSectSearchResults.classList.remove("hidden");
        } else {
            domSectSearchNoResults.classList.remove("hidden");
        }
    }

    function renderSearchCursor() {
        const previous = domListSearchResults.querySelector(".selected");
        const selected = domListSearchResults.children[curSearchIndex];
        if (previous !== selected) {
            previous?.classList.remove("selected");
            selected?.classList.add("selected");
        }
    }

    function updateModuleList() {
        moduleList.length = 0;
        moduleRoots.clear();
        linkTargets.clear();

        for (let i = 0;; i += 1) {
            const name = unwrapString(wasm_exports.module_name(i));
            if (name.length == 0) break;
            moduleList.push(name);

        }
    }

    function moduleRootDecl(index) {
        if (moduleRoots.has(index)) return moduleRoots.get(index);
        const name = moduleList[index];
        const prefix = name + "/";
        const files = JSON.parse(document.getElementById("sourceFiles").textContent)
            .filter(path => path.startsWith(prefix)).sort();
        // Resolve the configured entry point before generating links. Historical
        // archives may have an unrelated first file or an older root filename.
        const configuredRoot = (document.querySelector('meta[name="zaire-root-file"]')?.content || "")
            .replaceAll("\\", "/").replace(/^(?:\.\/)+/, "");
        const candidates = [configuredRoot, "root.zig", name + ".zig", "main.zig"].filter(Boolean);
        const path = candidates.map(file => prefix + file).find(path => files.includes(path)) || files[0];
        const root = (path && findFileRoot(path)) ?? wasm_exports.find_module_root(index);
        wasm_exports.set_module_root(index, root);
        moduleRoots.set(index, root);
        return root;
    }

    function getRootModuleSummary() {
        if (moduleList.length === 0) return "";
        const root_decl = moduleRootDecl(0);
        const docs_html = unwrapString(wasm_exports.decl_docs_html(root_decl, false));
        return extractFirstDocLine(docs_html);
    }

    function extractFirstDocLine(docs_html) {
        if (docs_html.length === 0) return "";

        const temp = document.createElement("div");
        temp.innerHTML = docs_html;

        for (const element of temp.querySelectorAll("p, li, dd, div")) {
            const text = normalizeWhitespace(element.textContent);
            if (text.length > 0) return text;
        }

        return normalizeWhitespace(temp.textContent);
    }

    function normalizeWhitespace(text) {
        return text.replace(/\s+/g, " ").trim();
    }

    function byDeclIndexName(a, b) {
        const a_name = declIndexName(a);
        const b_name = declIndexName(b);
        return operatorCompare(a_name, b_name);
    }

    function byDeclIndexName2(a, b) {
        const a_name = declIndexName(a.original);
        const b_name = declIndexName(b.original);
        return operatorCompare(a_name, b_name);
    }

    function compactSignature(html) {
        const container = document.createElement("div");
        container.innerHTML = html;
        const walker = document.createTreeWalker(container, NodeFilter.SHOW_TEXT);
        const nodes = [];
        let text = "";
        const protectedCharacters = [];
        while (walker.nextNode()) {
            const node = walker.currentNode;
            nodes.push({ node, start: text.length, length: node.data.length });
            const protectedText = node.parentElement.closest(".tok-str, .tok-comment") != null;
            for (let i = 0; i < node.data.length; i++) protectedCharacters.push(protectedText);
            text += node.data;
        }
        const removed = new Set();
        for (let i = 0; i < text.length; i++) {
            if (text[i] !== "," || protectedCharacters[i]) continue;
            let next = i + 1;
            while (/\s/.test(text[next] || "") && next < text.length) next++;
            if (text[next] === ")" && !protectedCharacters[next]) removed.add(i);
        }
        for (let i = 0; i < text.length; i++) {
            if (protectedCharacters[i] || !/\s/.test(text[i])) continue;
            let previous = i - 1;
            let next = i + 1;
            while (previous >= 0 && removed.has(previous)) previous--;
            while (next < text.length && (removed.has(next) || /\s/.test(text[next]))) next++;
            if (text[previous] === "(" || text[next] === ")" || /\s/.test(text[previous] || "")) removed.add(i);
        }
        for (const { node, start, length } of nodes) {
            node.data = Array.from({ length }, (_, offset) => {
                const index = start + offset;
                if (removed.has(index)) return "";
                return !protectedCharacters[index] && /\s/.test(text[index]) ? " " : text[index];
            }).join("");
        }
        return container.innerHTML;
    }

    // This is really for [XZLS]: https://github.com/pparaxan/xzls
    function cleanDocHtml(html) {
        const container = document.createElement("div");
        container.innerHTML = html;
        for (const paragraph of container.querySelectorAll("p, li, dd")) {
            if (paragraph.closest("pre")) continue;
            const walker = document.createTreeWalker(paragraph, NodeFilter.SHOW_TEXT);
            const nodes = [];
            let text = "";
            while (walker.nextNode()) {
                nodes.push({ node: walker.currentNode, start: text.length });
                text += walker.currentNode.data;
            }
            const matches = Array.from(text.matchAll(/^\s*\[release\]:[^\n]*/gm));
            for (const match of matches.reverse()) {
                const start = match.index;
                const end = start + match[0].length;
                const first = nodes.findLast(item => item.start <= start);
                const last = nodes.findLast(item => item.start < end);
                if (!first || !last) continue;
                const range = document.createRange();
                range.setStart(first.node, start - first.start);
                range.setEnd(last.node, end - last.start);
                range.deleteContents();
            }
            if (!paragraph.textContent.trim() && !paragraph.querySelector("img")) paragraph.remove();
        }
        return container.innerHTML;
    }

    function initializeProjectUi() {
        const timestamp = document.querySelector('meta[name="zaire-built-at"]')?.content;
        const date = new Date(Number(timestamp || NaN));
        const time = document.getElementById("buildDate");
        if (!Number.isNaN(date.getTime())) {
            time.dateTime = date.toISOString();
            time.textContent = new Intl.DateTimeFormat(undefined, { dateStyle: "medium" }).format(date);
            time.title = date.toLocaleString();
        } else {
            time.parentElement.classList.add("hidden");
        }
        const root = new Map();
        const files = JSON.parse(document.getElementById("sourceFiles").textContent);
        for (const file of files) {
            const segments = file.split("/");
            let directory = root;
            segments.forEach((segment, index) => {
                if (index === segments.length - 1) directory.set(segment, file);
                else {
                    if (!directory.has(segment)) directory.set(segment, new Map());
                    directory = directory.get(segment);
                }
            });
        }
        function renderDirectory(directory, depth) {
            const list = document.createElement("ul");
            const entries = Array.from(directory).sort(([a, av], [b, bv]) =>
                (typeof av === "string") - (typeof bv === "string") || a.localeCompare(b));
            for (const [name, value] of entries) {
                const item = document.createElement("li");
                if (typeof value === "string") {
                    const link = document.createElement("a");
                    link.textContent = name;
                    link.href = "#file/" + value;
                    link.dataset.path = value;
                    item.appendChild(link);
                } else {
                    const details = document.createElement("details");
                    details.open = depth === 0 && !window.matchMedia("(max-width: 640px)").matches;
                    const summary = document.createElement("summary");
                    summary.textContent = name + "/";
                    details.append(summary, renderDirectory(value, depth + 1));
                    item.appendChild(details);
                }
                list.appendChild(item);
            }
            return list;
        }
        document.getElementById("projectFiles").replaceChildren(renderDirectory(root, 0));
    }

    function decodeString(ptr, len) {
        if (len === 0) return "";
        return text_decoder.decode(new Uint8Array(wasm_exports.memory.buffer, ptr, len));
    }

    function unwrapString(bigint) {
        const ptr = Number(bigint & 0xffffffffn);
        const len = Number(bigint >> 32n);
        return decodeString(ptr, len);
    }

    function declTypeHtml(decl_index) {
        return unwrapString(wasm_exports.decl_type_html(decl_index));
    }

    function declDocsHtmlShort(decl_index) {
        return cleanDocHtml(unwrapString(wasm_exports.decl_docs_html(decl_index, true)));
    }

    function fullyQualifiedName(decl_index) {
        return unwrapString(wasm_exports.decl_fqn(decl_index));
    }

    function declIndexName(decl_index) {
        return unwrapString(wasm_exports.decl_name(decl_index));
    }

    function declSourceHtml(decl_index) {
        return unwrapString(wasm_exports.decl_source_html(decl_index));
    }

    function declLineNumbersHtml(decl_index) {
        return unwrapString(wasm_exports.decl_line_numbers_html(decl_index));
    }

    function declDoctestHtml(decl_index) {
        return unwrapString(wasm_exports.decl_doctest_html(decl_index));
    }

    function fnProtoHtml(decl_index, linkify_fn_name) {
        return compactSignature(unwrapString(wasm_exports.decl_fn_proto_html(decl_index, linkify_fn_name)));
    }

    function setQueryString(s) {
        const jsArray = text_encoder.encode(s);
        const len = jsArray.length;
        const ptr = wasm_exports.query_begin(len);
        const wasmArray = new Uint8Array(wasm_exports.memory.buffer, ptr, len);
        wasmArray.set(jsArray);
    }

    function executeQuery(query_string, ignore_case) {
        setQueryString(query_string);
        const ptr = wasm_exports.query_exec(ignore_case);
        const head = new Uint32Array(wasm_exports.memory.buffer, ptr, 1);
        const len = head[0];
        return new Uint32Array(wasm_exports.memory.buffer, ptr + 4, len);
    }

    function namespaceMembers(decl_index, include_private) {
        return unwrapSlice32(wasm_exports.namespace_members(decl_index, include_private));
    }

    function declFields(decl_index) {
        return unwrapSlice32(wasm_exports.decl_fields(decl_index));
    }

    function declParams(decl_index) {
        return unwrapSlice32(wasm_exports.decl_params(decl_index));
    }

    function declErrorSet(decl_index) {
        return unwrapSlice64(wasm_exports.decl_error_set(decl_index));
    }

    function errorSetNodeList(base_decl, err_set_node) {
        return unwrapSlice64(wasm_exports.error_set_node_list(base_decl, err_set_node));
    }

    function unwrapSlice32(bigint) {
        const ptr = Number(bigint & 0xffffffffn);
        const len = Number(bigint >> 32n);
        if (len === 0) return [];
        return new Uint32Array(wasm_exports.memory.buffer, ptr, len);
    }

    function unwrapSlice64(bigint) {
        const ptr = Number(bigint & 0xffffffffn);
        const len = Number(bigint >> 32n);
        if (len === 0) return [];
        return new BigUint64Array(wasm_exports.memory.buffer, ptr, len);
    }

    function findDecl(fqn) {
        setInputString(fqn);
        const result = wasm_exports.find_decl();
        if (result === -1) return null;
        return result;
    }

    function findFileRoot(path) {
        setInputString(path);
        const result = wasm_exports.find_file_root();
        if (result === -1) return null;
        return result;
    }

    function declParent(decl_index) {
        const result = wasm_exports.decl_parent(decl_index);
        if (result === -1) return null;
        return result;
    }

    function fnErrorSet(decl_index) {
        const result = wasm_exports.fn_error_set(decl_index);
        if (result === 0) return null;
        return result;
    }

    function setInputString(s) {
        const jsArray = text_encoder.encode(s);
        const len = jsArray.length;
        const ptr = wasm_exports.set_input_string(len);
        const wasmArray = new Uint8Array(wasm_exports.memory.buffer, ptr, len);
        wasmArray.set(jsArray);
    }

    var currentVersion = null;
    var isVersionOpen = false;

    function initVersion() {
        currentVersion = document.querySelector('meta[name="zaire-version"]')?.getAttribute("content") || "master";

        const branchName = document.querySelector('meta[name="zaire-branch"]')?.getAttribute("content") || "master";
        const isDev = currentVersion === branchName || currentVersion === "master";
        const deployUrl = document.querySelector('meta[name="zaire-url"]')?.getAttribute("content") || "";
        const versionBtn = document.getElementById("versionButton");
        const versionDropdown = document.getElementById("versionDropdown");
        const versionList = document.getElementById("versionList");


        if (!versionBtn) return;

        versionBtn.addEventListener("click", function(e) {
            e.stopPropagation();
            isVersionOpen = !isVersionOpen;
            versionDropdown.classList.toggle("hidden", !isVersionOpen);
            versionBtn.classList.toggle("active", isVersionOpen);
            versionBtn.setAttribute("aria-expanded", String(isVersionOpen));
        });

        document.addEventListener("click", function() {
            if (isVersionOpen) {
                isVersionOpen = false;
                versionDropdown.classList.add("hidden");
                versionBtn.classList.remove("active");
                versionBtn.setAttribute("aria-expanded", "false");
            }
        });

        if (versionList) {
            var versionsUrl = "";
            if (deployUrl) {
                versionsUrl = deployUrl.replace(/\/+$/, "") + "/versions.json";
            } else {
                versionsUrl = isDev ? "versions.json" : "../versions.json";
            }

            var masterUrl = deployUrl ? deployUrl.replace(/\/+$/, "") + "/" : (isDev ? "." : "..");
            var versionBaseUrl = deployUrl ? deployUrl.replace(/\/+$/, "") : (isDev ? "." : "..");

            fetch(versionsUrl)
                .then(function(r) { if (!r.ok) throw new Error(); return r.json(); })
                .then(function(db) {
                    renderVersionList(versionList, versionBtn, db, masterUrl, versionBaseUrl, isDev, branchName);
                })
                .catch(function() {
                    renderVersionList(versionList, versionBtn, null, masterUrl, versionBaseUrl, isDev, branchName);
                });
        }
    }

    function renderVersionList(versionList, versionBtn, db, masterUrl, versionBaseUrl, isDev, branchName) {
        if (versionBtn) {
            versionBtn.textContent = currentVersion;
        }

        versionList.innerHTML = "";

        var allVersions = db ? db.versions.slice() : [];

        allVersions.sort(function(a, b) {
            return compareVersions(b, a);
        });

        allVersions.forEach(function(v) {
            var item = document.createElement("a");
            item.className = "version-item" + (v === currentVersion ? " current" : "");
            item.href = versionBaseUrl + "/" + v + "/";
            item.textContent = v;
            versionList.appendChild(item);
        });

        var masterItem = document.createElement("a");
        masterItem.className = "version-item master" + (isDev ? " current" : "");
        masterItem.href = masterUrl;
        masterItem.textContent = branchName;
        versionList.appendChild(masterItem);
    }

    function compareVersions(a, b) {
        var va = a.replace(/^v/, "").split(".").map(Number);
        var vb = b.replace(/^v/, "").split(".").map(Number);
        for (var i = 0; i < Math.max(va.length, vb.length); i++) {
            var na = va[i] || 0;
            var nb = vb[i] || 0;
            if (na !== nb) return na - nb;
        }
        return 0;
    }

    document.querySelector(".skip-link").addEventListener("click", function(event) {
        event.preventDefault();
        document.getElementById("docsContent").focus();
    });

    initializeProjectUi();
    initVersion();
})();
