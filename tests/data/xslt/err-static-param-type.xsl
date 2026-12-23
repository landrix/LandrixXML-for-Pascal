<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- a static parameter without a value whose type needs one: XTDE0050 (implicitly mandatory, XSLT 3.0 9.2.2) -->
<xsl:param name="p" static="yes" as="xs:integer"/>
<xsl:template match="/"><r/></xsl:template>
</xsl:stylesheet>
