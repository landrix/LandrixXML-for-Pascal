<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- the result of a typed template: FOTY0013 for a map inside an array -->
<xsl:template match="/"><out><xsl:call-template name="f"/></out></xsl:template>
<xsl:template name="f" as="xs:string"><xsl:sequence select="[map{}]"/></xsl:template>
</xsl:stylesheet>
