ad_library {
    Regression tests for XoWiki datasource inspection and index cleanup.
}

aa_register_case -cats {api db} -procs {
    ::xowiki::datasource
} xowiki_datasource_read_only {
    Read-only inspection preserves indexed revisions, while normal datasource
    extraction retains its old-revision cleanup behavior. All fixture data
    is created and rolled back within the testcase.
} {
    aa_run_with_teardown -rollback -test_code {
        set package_id [acs::test::require_package_instance -package_key xowiki]
        ::xowiki::Package initialize -package_id $package_id
        set page [::xowiki::Page new \
                      -name en:datasource-inspection-[ns_uuid] \
                      -title "Inspection fixture" \
                      -package_id $package_id \
                      -parent_id [::$package_id folder_id] \
                      -text [list "OpenACS inspection fixture" text/plain] \
                      -destroy_on_cleanup]
        $page save_new
        set old_revision [$page revision_id]
        $page title "Inspection fixture updated"
        $page save
        set revision_id [$page revision_id]
        aa_true "Fixture has two different revisions" {$old_revision != $revision_id}

        set has_index [::xo::db::require exists_table txt]
        if {$has_index} {
            db_dml fixture_index_old {insert into txt (object_id) values (:old_revision)}
            db_dml fixture_index_new {insert into txt (object_id) values (:revision_id)}
        }

        set inspected [::xowiki::datasource -read_only -nocleanup $revision_id]
        aa_equals "Inspection returns the requested revision" [dict get $inspected object_id] $revision_id
        aa_equals "Inspection returns the page title" [dict get $inspected title] "Inspection fixture updated"
        aa_true "Inspection returns the page text" \
            {[string first "OpenACS inspection fixture" [dict get $inspected content]] >= 0}
        if {$has_index} {
            aa_equals "Inspection preserves the older index entry" [db_string fixture_old_count {
                select count(*) from txt where object_id = :old_revision
            }] 1
            aa_equals "Inspection preserves the current index entry" [db_string fixture_new_count {
                select count(*) from txt where object_id = :revision_id
            }] 1
        }

        set normal [::xowiki::datasource -nocleanup $revision_id]
        aa_equals "Inspection and normal extraction return the same content" \
            [dict get $inspected content] [dict get $normal content]
        if {$has_index} {
            aa_equals "Normal extraction still removes the older index entry" [db_string fixture_old_count {
                select count(*) from txt where object_id = :old_revision
            }] 0
            aa_equals "Normal extraction retains the current index entry" [db_string fixture_new_count {
                select count(*) from txt where object_id = :revision_id
            }] 1
        }
        # Keep custom renderers in the inspection path. The datasource
        # obtains this same revision instance and calls search_render.
        set rendered_page [::xowiki::Package instantiate_page_from_id -revision_id $revision_id]
        $rendered_page proc search_render {} {
            return [list mime text/plain text "Custom inspection content" \
                        title "Custom renderer title" keywords {custom renderer}]
        }
        if {$has_index} {
            db_dml fixture_index_old {insert into txt (object_id) values (:old_revision)}
        }
        set custom_inspected [::xowiki::datasource -read_only -nocleanup $revision_id]
        aa_equals "Inspection uses custom renderer content" [dict get $custom_inspected content] "Custom inspection content"
        aa_equals "Inspection preserves custom renderer title" [dict get $custom_inspected title] "Custom renderer title"
        aa_equals "Inspection preserves custom renderer keywords" [dict get $custom_inspected keywords] {custom renderer}
        if {$has_index} {
            aa_equals "Custom-renderer inspection preserves the older entry" [db_string fixture_old_count {
                select count(*) from txt where object_id = :old_revision
            }] 1
        }
        set custom_normal [::xowiki::datasource -nocleanup $revision_id]
        aa_equals "Both modes use the custom renderer" \
            [dict get $custom_inspected content] [dict get $custom_normal content]
        if {$has_index} {
            aa_equals "Normal custom rendering still cleans up the older entry" [db_string fixture_old_count {
                select count(*) from txt where object_id = :old_revision
            }] 0
        }

    } -teardown_code {
        ::xo::at_cleanup
    }
}
