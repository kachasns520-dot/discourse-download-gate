import  DPageSubheader from "discourse/ui-kit/d-page-subheader";
import { i18n } from "discourse-i18n";
import  DownloadGateList from "../../../../components/download-gate-list.gjs";

export default <template>
  <DPageSubheader
    @titleLabel={{i18n "download_gate.admin.title"}}
    @descriptionLabel={{i18n "download_gate.admin.description"}}
  >
    <:actions as |actions|>
      <actions.Primary
        @label="download_gate.admin.new"
        @icon="plus"
        @route="adminPlugins.show.download-gate.new"
      />
    </:actions>
  </DPageSubheader>

  <DownloadGateList @data={{@model}} />
</template>;
