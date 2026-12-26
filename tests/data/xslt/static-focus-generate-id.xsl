<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <!-- generate-id() without an argument depends on the context item -->
  <xsl:output omit-xml-declaration="yes"/>
  <xsl:variable name="layout" static="yes" select="parse-xml('&lt;l>&lt;column/>&lt;column/>&lt;/l>')"/>
  <xsl:variable name="ids" static="yes" select="$layout/l/column ! (if (@id) then string(@id) else generate-id())"/>
  <xsl:template match="/"><o n="{count(distinct-values($ids))}"/></xsl:template>
</xsl:stylesheet>
