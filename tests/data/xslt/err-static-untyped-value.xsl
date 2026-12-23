<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<xsl:variable name="v" static="yes" as="xs:integer" select="xs:untypedAtomic('a')"/>
<xsl:template match="/"><r/></xsl:template>
</xsl:stylesheet>
