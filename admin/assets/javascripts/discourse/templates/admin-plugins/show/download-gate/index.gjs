import  DPageSubheader from "discourse/ui-kit/d-page-subheader";
import { i18n } from "discourse-i18n";
import  DownloadGateList from "../../../../components/download-gate-list.gjs";

export default <template>
  <DPageSubheader
    @descriptionLabel={{i18n "download_gate.admin.description"}}
    @titleLabel={{i18n "download_gate.admin.title"}}
  >
    <:actions as |actions|>
      <actions.Primary
        @icon="plus"
        @label="download_gate.admin.new"
        @route="adminPlugins.show.download-gate.new"
      />
    </:actions>
  </DPageSubheader>

  <DownloadGateList @data={{@model}} />
</template>;
