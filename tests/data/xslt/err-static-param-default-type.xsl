<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- the default value of a static parameter does not match its type: XTTE0590 (XSLT 3.0 9.2.1) -->
<xsl:param name="p" static="yes" as="xs:integer" select="'a'"/>
<xsl:template match="/"><r/></xsl:template>
</xsl:stylesheet>
