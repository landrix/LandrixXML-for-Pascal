<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- a local variable with as: FOTY0013 for a map inside an array -->
<xsl:template match="/"><xsl:variable name="v" as="xs:string" select="[map{}]"/><out><xsl:value-of select="$v"/></out></xsl:template>
</xsl:stylesheet>
