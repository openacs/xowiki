aa_register_case \
    -cats {smoke production_safe} \
    -procs {
        "::acs::test::require_package_instance"
        "::xo::PackageMgr instproc initialize"
        "::xowiki::Page instproc include"

        "::xo::OrderedComposite::IndexCompare instproc __compare"
        "::xowiki::includelet::toc instproc build_toc"
        "::xowiki::includelet::toc instproc initialize"
        "::xowiki::includelet::toc instproc render"
        "::xowiki::includelet::toc instproc render_list"
        "::xowiki::includelet::toc instproc render_yui_list"
    } \
    includelet_toc {

        Test includelet "toc".

    } {
        set system_locale [lang::system::locale]
        set instance /xowiki-test
        set package_id [::acs::test::require_package_instance \
                            -package_key xowiki \
                            -empty \
                            -instance_name $instance]
        try {

            ::xowiki::Package initialize -package $package_id
            set root_folder_id [::$package_id folder_id]

            lang::system::set_locale en_US
            set f_id [::xowiki::test::require_folder \
                          "toc-folder" $root_folder_id $package_id]

            #
            # Create pages for toc testing, including page_order comparisons
            #
            foreach po {
                1
                1.1
                1.1.1
                1.10
                1.2
                10
                10.1
                100
                2
                2.1
                3
                3.1
                4
                9
            } {
                set id($po) [xowiki::test::require_page \
                                 -page_order $po \
                                 en:p$po $f_id $package_id]
            }
            ::xo::db::CrClass get_instance_from_db -item_id $id(1)

            foreach includelet {
                {toc -full 1 -decoration plain}
                {toc -style list -expand_all true -decoration plain}
                {toc -style yuitree -decoration none}
            } {
                aa_section "$includelet"

                set HTML [$id(1) include $includelet]
                #ns_log notice "R $includelet => $HTML "

                acs::test::dom_html root $HTML {
                    set elements [lmap node [$root selectNodes //li] {lindex [$node asText] 0}]
                }
                aa_log "elements: $elements"

                aa_true "find 1.1"  {[lsearch $elements 1.1] > -1}
                aa_true "find 1.2"  {[lsearch $elements 1.2] > -1}
                aa_true "find 1.10" {[lsearch $elements 1.10] > -1}
                aa_true "find 9"    {[lsearch $elements 9] > -1}
                aa_true "find 100"  {[lsearch $elements 100] > -1}

                aa_true "1.1 before 1.2"  {[lsearch $elements 1.1] < [lsearch $elements 1.2]}
                aa_true "1.2 before 1.10" {[lsearch $elements 1.2] < [lsearch $elements 1.10]}
                aa_true "3.1 before 9"    {[lsearch $elements 3.1] < [lsearch $elements 9]}
                aa_true "2 before 100"    {[lsearch $elements 2]   < [lsearch $elements 100]}
            }

        } finally {
            lang::system::set_locale $system_locale

            # set node_id [site_node::get_node_id -url /$instance]
            # site_node::unmount -node_id $node_id
            # site_node::delete -node_id $node_id -delete_package
        }
    }

aa_register_case \
    -cats {smoke production_safe} \
    -procs {
        "::xowiki::includelet::child-resources instproc render"
        "::xowiki::includelet::child-resources instproc sort_parameter"
        "::xowiki::includelet::child-resources instproc sort_table"
        "::xo::Table::TABLE::Field instproc renderSortLabels"
    } \
    includelet_childresources_nested_sort {
        Exercise independent sort links and ordering in two tables on
        an included wiki page.
    } {
        set instance /xowiki-test
        set package_id [::acs::test::require_package_instance \
                            -package_key xowiki -empty -instance_name $instance]
        set user_info {}
        try {
            ::xowiki::Package initialize -package $package_id
            set user_info [::acs::test::user::create -email xowiki-sort@acs-testing.test -admin]
            set folder [::xowiki::test::require_folder \
                            nested-sort [::$package_id folder_id] $package_id]
            foreach name {en:sort-row-a en:sort-row-z} {
                ::xowiki::test::require_page $name $folder $package_id
            }
            set markup {<p>{{child-resources -parent .. -columns name -regexp {^en:sort-row-} -orderby name,asc}}</p>}
            set entry_id [::xowiki::test::require_page \
                              -text [list "$markup\n$markup" text/html] \
                              en:sort-entry $folder $package_id]
            ::xowiki::test::require_page \
                -text [list {<p>{{en:sort-entry}}</p>} text/html] \
                en:sort-host $folder $package_id

            set first child_resources_orderby_${entry_id}_1
            set second child_resources_orderby_${entry_id}_2
            set host $instance/nested-sort/sort-host
            foreach {order expected} {
                name,desc {sort-row-z sort-row-a}
                unknown,desc {sort-row-a sort-row-z}
                publish_status.cssclass,asc {sort-row-a sort-row-z}
                name,sideways {sort-row-a sort-row-z}
                name,asc,extra {sort-row-a sort-row-z}
            } {
                set response [::acs::test::http -user_info $user_info \
                                  "$host?$first=$order&$second=name,asc&orderby=publish_status.cssclass,asc&summary=0"]
                ::acs::test::reply_has_status_code $response 200
                ::acs::test::dom_html root [dict get $response body] {
                    foreach {key expected_rows} [list $first $expected $second {sort-row-a sort-row-z}] {
                        set table [$root selectNodes [format {//*[@id='%s']//table} $key]]
                        aa_equals "$key has one table for $order" [llength $table] 1
                        if {[llength $table] != 1} { continue }
                        set rows [lmap cell [$table selectNodes {.//tbody/tr/td}] {
                            if {![regexp {sort-row-[az]} [$cell asText] name]} { continue }
                            set name
                        }]
                        aa_equals "$key rows for $order" $rows $expected_rows
                    }
                    set links [$root selectNodes [format {//*[@id='%s']//th//a[@href]} $first]]
                    aa_equals "The first table has one sort link" [llength $links] 1
                    if {[llength $links] == 1} {
                        lassign [split [$links getAttribute href] #] url fragment
                        lassign [split $url ?] path query
                        set params [ns_parsequery $query]
                        aa_equals "Sort stays on the containing page" $path $host
                        aa_equals "Sort returns to the first table" $fragment $first
                        aa_equals "Next click toggles the first sort" [ns_set get $params $first] \
                            [expr {$order eq "name,desc" ? "name,asc" : "name,desc"}]
                        aa_equals "Second sort is preserved" [ns_set get $params $second] name,asc
                        aa_equals "Legacy outer sort is preserved" \
                            [ns_set get $params orderby] publish_status.cssclass,asc
                        aa_equals "Other outer options are preserved" [ns_set get $params summary] 0
                    }
                }
            }

            set response [::acs::test::http -user_info $user_info $instance/nested-sort/sort-entry]
            ::acs::test::reply_has_status_code $response 200
            ::acs::test::dom_html root [dict get $response body] {
                set links [$root selectNodes {//th//a[starts-with(substring-after(@href, '?'), 'orderby=')]}]
                aa_equals "The first directly requested table keeps the legacy sort parameter" \
                    [llength $links] 1
            }
        } finally {
            if {$user_info ne ""} {
                ::acs::test::user::delete -user_id [dict get $user_info user_id]
            }
        }
    }


aa_register_case \
    -cats {smoke production_safe} \
    -procs {
        "::acs::test::require_package_instance"
        "::xo::PackageMgr instproc initialize"
        "::xowiki::Page instproc include"

        "::xo::OrderedComposite instproc __compare"
        "::xowiki::FormPage proc get_all_children"
        "::xowiki::includelet::child-resources instproc render"
    } \
    includelet_childresources {

        Test includelet "child-resources". In particular this tests
        the effects of ns_strcoll (when available) for UTF-8 collation
        sequence. Notice, that the C-library is differently
        implemented in e.g. Linux and BSD* systems, but for the used test
        case it should be identical.

    } {
        set system_locale [lang::system::locale]
        set instance /xowiki-test
        set package_id [::acs::test::require_package_instance \
                            -package_key xowiki \
                            -empty \
                            -instance_name $instance]
        try {

            ::xowiki::Package initialize -package $package_id
            set root_folder_id [::$package_id folder_id]

            lang::system::set_locale en_US
            set f_id [::xowiki::test::require_folder \
                          "childresources-folder" $root_folder_id $package_id]

            #
            # Create sample pages for testing
            #
            foreach {title} {
                a
                A
                b
                c
                Bor
                Bar
                Bär
                bb
                -bb
                zz
            } {
                set id($title) [xowiki::test::require_form_page \
                                 -title $title \
                                 en:p$title $f_id $package_id]
            }
            ::xo::db::CrClass get_instance_from_db -item_id $id(a)

            foreach includelet {
                {child-resources -parent .. -columns {name title} -orderby title,asc}
            } {
                aa_section "$includelet"

                set HTML [$id(a) include $includelet]
                #ns_log notice "RRR $includelet => $HTML "

                acs::test::dom_html root $HTML {
                    set elements [lmap node [$root selectNodes {//tr/td[last()]}] {lindex [$node asText] 0}]
                }
                aa_log "elements: $elements"

                #
                # Run these test only when "ns_strcoll" is available
                #
                if {![::acs::icanuse "ns_strcoll"]} {
                    continue
                }

                aa_true "find Bar"  {[lsearch $elements Bar] > -1}
                aa_true "find Bär"  {[lsearch $elements Bär] > -1}
                aa_true "find Bor"  {[lsearch $elements Bor] > -1}

                aa_true "Bar before Bär"  {[lsearch $elements Bar] < [lsearch $elements Bär]}
                aa_true "Bar before Bor"  {[lsearch $elements Bar] < [lsearch $elements Bor]}
                aa_true "Bar before Bär"  {[lsearch $elements Bar] < [lsearch $elements Bär]}
                aa_true "Bär before Bor"  {[lsearch $elements Bär] < [lsearch $elements Bor]}
            }

        } finally {
            lang::system::set_locale $system_locale

            # set node_id [site_node::get_node_id -url /$instance]
            # site_node::unmount -node_id $node_id
            # site_node::delete -node_id $node_id -delete_package
        }
    }
