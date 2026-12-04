<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<xsl:template match="/"><o><xsl:message>a<xsl:sequence select="abs#1, function($x) { $x }"/></xsl:message>m</o></xsl:template>
</xsl:stylesheet>
