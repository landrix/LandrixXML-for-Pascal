<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- xsl:evaluate with a schema-aware attribute without a value template that is no boolean -->
<xsl:template match="/"><out><xsl:evaluate xpath="'1'" schema-aware="maybe"/></out></xsl:template>
</xsl:stylesheet>
