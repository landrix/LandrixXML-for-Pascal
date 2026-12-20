<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- the select value of a static variable does not match its type: XTDE0050 (Saxon) -->
<xsl:variable name="v" static="yes" as="xs:integer" select="'a'"/>
<xsl:template match="/"><r/></xsl:template>
</xsl:stylesheet>
