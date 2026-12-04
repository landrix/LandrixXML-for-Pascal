<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<xsl:output method="text"/>
<xsl:template match="/">
<xsl:value-of select="concat(format-number(12, '0', ()), ' ', deep-equal(1, 1, ()), ' ', xs:numeric((1, abs#1)), ' ', function-available('document', 2), ' ', doc-available(xs:untypedAtomic('nope.xml')))"/>
</xsl:template>
</xsl:stylesheet>
